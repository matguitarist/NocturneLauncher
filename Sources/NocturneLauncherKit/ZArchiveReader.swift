import Darwin
import Foundation

/// Pure-Swift reader & extractor for Exzap's ZArchive (`.zar` / `.wua`) format used by Xenia and Xbox 360
/// archives. Uses dynamic `libzstd` (`dlopen`) for 64 KiB Zstandard block decompression with zero compile-time
/// Homebrew linkage.
public final class ZArchiveReader: @unchecked Sendable {
    public struct FileEntry: Equatable, Sendable {
        public var path: String
        public var offset: UInt64
        public var size: UInt64
    }

    public enum Failure: Error, Equatable, Sendable {
        case notZArchive
        case corrupt
        case missingZstd
        case decompressionFailed
    }

    static let magic: UInt32 = 0x169f_52d6
    static let version1: UInt32 = 0x61bf_3a01
    static let footerSize = 144
    static let blockSize = 64 * 1024
    static let entriesPerOffsetRecord = 16
    static let offsetRecordSize = 8 + 2 * entriesPerOffsetRecord // 40 bytes
    static let dirEntrySize = 16

    struct OffsetRecord {
        var baseOffset: UInt64
        var sizes: [UInt16] // stored as compressedSize - 1
    }

    struct RawDirEntry {
        var nameOffsetAndFlag: UInt32
        var field1: UInt32
        var field2: UInt32
        var field3: UInt32

        var isFile: Bool { (nameOffsetAndFlag & 0x8000_0000) != 0 }
        var nameOffset: Int { Int(nameOffsetAndFlag & 0x7FFF_FFFF) }
        var fileOffset: UInt64 { UInt64(field1) | (UInt64(field3 & 0xFFFF) << 32) }
        var fileSize: UInt64 { UInt64(field2) | (UInt64((field3 >> 16) & 0xFFFF) << 32) }
        var nodeStartIndex: Int { Int(field1) }
        var nodeCount: Int { Int(field2) }
    }

    private let data: Data
    private let compressedDataOffset: UInt64
    private let offsetRecords: [OffsetRecord]
    private let names: Data
    private let tree: [RawDirEntry]

    public static func isZArchive(_ data: Data) -> Bool {
        guard data.count >= footerSize else { return false }
        let start = data.count - footerSize
        let ver = readU32BE(data, at: start + 136)
        let mag = readU32BE(data, at: start + 140)
        return mag == magic && ver == version1
    }

    public init(data: Data) throws(Failure) {
        guard Self.isZArchive(data) else { throw .notZArchive }
        self.data = data
        let f = data.count - Self.footerSize

        let secCompOff = Self.readU64BE(data, at: f + 0)
        let secCompSize = Self.readU64BE(data, at: f + 8)
        let secRecOff = Self.readU64BE(data, at: f + 16)
        let secRecSize = Self.readU64BE(data, at: f + 24)
        let secNamesOff = Self.readU64BE(data, at: f + 32)
        let secNamesSize = Self.readU64BE(data, at: f + 40)
        let secTreeOff = Self.readU64BE(data, at: f + 48)
        let secTreeSize = Self.readU64BE(data, at: f + 56)

        let total = UInt64(data.count)
        guard secCompOff <= total, secCompSize <= total - secCompOff,
              secRecOff <= total, secRecSize <= total - secRecOff,
              secNamesOff <= total, secNamesSize <= total - secNamesOff,
              secTreeOff <= total, secTreeSize <= total - secTreeOff,
              secRecSize % UInt64(Self.offsetRecordSize) == 0,
              secTreeSize % UInt64(Self.dirEntrySize) == 0,
              secTreeSize >= UInt64(Self.dirEntrySize)
        else {
            throw .corrupt
        }

        self.compressedDataOffset = secCompOff

        let recCount = Int(secRecSize) / Self.offsetRecordSize
        var records: [OffsetRecord] = []
        records.reserveCapacity(recCount)
        for i in 0..<recCount {
            let base = Int(secRecOff) + i * Self.offsetRecordSize
            let baseOff = Self.readU64BE(data, at: base)
            var sizes: [UInt16] = []
            sizes.reserveCapacity(Self.entriesPerOffsetRecord)
            for j in 0..<Self.entriesPerOffsetRecord {
                sizes.append(Self.readU16BE(data, at: base + 8 + j * 2))
            }
            records.append(OffsetRecord(baseOffset: baseOff, sizes: sizes))
        }
        self.offsetRecords = records

        self.names = data[Int(secNamesOff)..<Int(secNamesOff + secNamesSize)]

        let treeCount = Int(secTreeSize) / Self.dirEntrySize
        var entries: [RawDirEntry] = []
        entries.reserveCapacity(treeCount)
        for i in 0..<treeCount {
            let base = Int(secTreeOff) + i * Self.dirEntrySize
            entries.append(RawDirEntry(
                nameOffsetAndFlag: Self.readU32BE(data, at: base),
                field1: Self.readU32BE(data, at: base + 4),
                field2: Self.readU32BE(data, at: base + 8),
                field3: Self.readU32BE(data, at: base + 12)
            ))
        }
        self.tree = entries
    }

    public convenience init(url: URL) throws(Failure) {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { throw .corrupt }
        try self.init(data: data)
    }

    /// Lists all files in the archive with forward-slash relative paths.
    public func listFiles() -> [FileEntry] {
        var result: [FileEntry] = []
        guard !tree.isEmpty, !tree[0].isFile else { return result }
        walk(dirIndex: 0, prefix: "", into: &result, depth: 0)
        return result
    }

    private func walk(dirIndex: Int, prefix: String, into result: inout [FileEntry], depth: Int) {
        guard depth < 64, dirIndex < tree.count else { return }
        let dir = tree[dirIndex]
        let start = dir.nodeStartIndex
        let end = min(start + dir.nodeCount, tree.count)
        guard start >= 0, start <= end else { return }
        for idx in start..<end {
            let node = tree[idx]
            let name = readName(at: node.nameOffset)
            if name.isEmpty || name == "." || name == ".." { continue }
            let path = prefix.isEmpty ? name : "\(prefix)/\(name)"
            if node.isFile {
                result.append(FileEntry(path: path, offset: node.fileOffset, size: node.fileSize))
            } else {
                walk(dirIndex: idx, prefix: path, into: &result, depth: depth + 1)
            }
        }
    }

    private func readName(at offset: Int) -> String {
        guard offset >= 0, offset != 0x7FFF_FFFF, offset < names.count else { return "" }
        let base = names.startIndex + offset
        let b0 = names[base]
        let length: Int
        let textStart: Int
        if (b0 & 0x80) != 0 {
            guard offset + 1 < names.count else { return "" }
            let b1 = names[base + 1]
            length = Int(b0 & 0x7F) | (Int(b1) << 7)
            textStart = offset + 2
        } else {
            length = Int(b0 & 0x7F)
            textStart = offset + 1
        }
        guard textStart + length <= names.count else { return "" }
        let slice = names[(names.startIndex + textStart)..<(names.startIndex + textStart + length)]
        return String(bytes: slice, encoding: .utf8) ?? String(bytes: slice, encoding: .windowsCP1252) ?? ""
    }

    /// Reads the complete contents of `entry` by decompressing only its 64 KiB blocks.
    public func readFile(_ entry: FileEntry) throws(Failure) -> Data {
        if entry.size == 0 { return Data() }
        var out = Data()
        out.reserveCapacity(Int(entry.size))
        var remaining = entry.size
        var curOffset = entry.offset
        var cachedBlockIndex: UInt64 = .max
        var cachedBlock = Data()

        while remaining > 0 {
            let blockIndex = curOffset / UInt64(Self.blockSize)
            let inBlockOffset = Int(curOffset % UInt64(Self.blockSize))
            if blockIndex != cachedBlockIndex {
                cachedBlock = try readBlock(index: Int(blockIndex))
                cachedBlockIndex = blockIndex
            }
            let avail = cachedBlock.count - inBlockOffset
            guard avail > 0 else { throw .corrupt }
            let take = min(avail, Int(remaining))
            out.append(cachedBlock[inBlockOffset..<(inBlockOffset + take)])
            curOffset += UInt64(take)
            remaining -= UInt64(take)
        }
        return out
    }

    /// Extracts all files (optionally stripping a common `stripPrefix`) into `destination`.
    public func extract(into destination: URL, stripPrefix: String = "") throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        for entry in listFiles() {
            var rel = entry.path
            if !stripPrefix.isEmpty {
                guard rel.hasPrefix(stripPrefix) else { continue }
                rel = String(rel.dropFirst(stripPrefix.count))
            }
            let parts = rel.split(separator: "/").map(String.init)
            guard !parts.isEmpty, !parts.contains("..") else { continue }
            var target = destination
            for p in parts { target = target.appending(path: p) }
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            let bytes = try readFile(entry)
            try bytes.write(to: target, options: .atomic)
        }
    }

    private func readBlock(index: Int) throws(Failure) -> Data {
        let recIdx = index / Self.entriesPerOffsetRecord
        let subIdx = index % Self.entriesPerOffsetRecord
        guard recIdx < offsetRecords.count else { throw .corrupt }
        let rec = offsetRecords[recIdx]
        var relOff = rec.baseOffset
        for i in 0..<subIdx {
            relOff += UInt64(rec.sizes[i]) + 1
        }
        let compSize = Int(rec.sizes[subIdx]) + 1
        let absOff = Int(compressedDataOffset + relOff)
        guard absOff >= 0, absOff + compSize <= data.count else { throw .corrupt }
        let slice = data[absOff..<(absOff + compSize)]
        // ZArchive stores uncompressed 64 KiB blocks when compressed size == 65536 (0xFFFF + 1).
        if compSize == Self.blockSize {
            return Data(slice)
        }
        return try ZstdLoader.decompress(slice, maxOutput: Self.blockSize)
    }

    private static func readU16BE(_ d: Data, at o: Int) -> UInt16 {
        (UInt16(d[o]) << 8) | UInt16(d[o + 1])
    }

    private static func readU32BE(_ d: Data, at o: Int) -> UInt32 {
        (UInt32(d[o]) << 24) | (UInt32(d[o + 1]) << 16) | (UInt32(d[o + 2]) << 8) | UInt32(d[o + 3])
    }

    private static func readU64BE(_ d: Data, at o: Int) -> UInt64 {
        (UInt64(readU32BE(d, at: o)) << 32) | UInt64(readU32BE(d, at: o + 4))
    }
}

/// Dynamically loads `libzstd` at runtime (no compile-time Homebrew dependency).
private enum ZstdLoader {
    typealias DecompressFn = @convention(c) (UnsafeMutableRawPointer?, Int, UnsafeRawPointer?, Int) -> Int
    typealias IsErrorFn = @convention(c) (Int) -> UInt32

    private static let funcs: (decompress: DecompressFn, isError: IsErrorFn)? = {
        let candidates = [
            "libzstd.1.dylib",
            "/opt/homebrew/lib/libzstd.1.dylib",
            "/usr/local/lib/libzstd.1.dylib",
            "libzstd.dylib",
            "/opt/homebrew/lib/libzstd.dylib",
        ]
        for path in candidates {
            if let handle = dlopen(path, RTLD_NOW | RTLD_LOCAL),
               let d = dlsym(handle, "ZSTD_decompress"),
               let e = dlsym(handle, "ZSTD_isError") {
                return (unsafeBitCast(d, to: DecompressFn.self), unsafeBitCast(e, to: IsErrorFn.self))
            }
        }
        return nil
    }()

    static func decompress(_ compressed: Data, maxOutput: Int) throws(ZArchiveReader.Failure) -> Data {
        guard let funcs else { throw .missingZstd }
        var out = Data(count: maxOutput)
        let written: Int = out.withUnsafeMutableBytes { dst in
            compressed.withUnsafeBytes { src in
                funcs.decompress(dst.baseAddress, maxOutput, src.baseAddress, compressed.count)
            }
        }
        guard funcs.isError(written) == 0, written <= maxOutput else { throw .decompressionFailed }
        out.count = written
        return out
    }
}

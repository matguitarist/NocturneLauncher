import CryptoKit
import Foundation

/// Narrow Xbox 360 STFS (`LIVE` / `PIRS` / `CON `) package reader & extractor matching
/// `birabittoh/NocturneRecomp/scripts/extract_game.py`.
public enum STFSExtractor {
    public struct Entry: Sendable {
        public var index: Int
        public var name: String
        public var flags: UInt8
        public var blocks: Int
        public var startBlock: Int
        public var parent: UInt16
        public var size: Int

        public var isDirectory: Bool { (flags & 0x80) != 0 }
    }

    public enum Failure: Error, Equatable, Sendable {
        case notSTFS
        case missingDefaultXex
        case corrupt
    }

    static let blockSize = 0x1000
    static let fileTableOffset = 0xC000
    static let fileTableEntrySize = 0x40
    static let rootParent: UInt16 = 0xFFFF
    static let endOfChain = 0xFFFFFF

    static let validMagics: Set<Data> = [
        Data("LIVE".utf8),
        Data("PIRS".utf8),
        Data("CON ".utf8),
    ]

    public static func isSTFS(_ data: Data) -> Bool {
        data.count > fileTableOffset + fileTableEntrySize && validMagics.contains(data.prefix(4))
    }

    static func physicalBlock(_ logical: Int) -> Int {
        let group = logical / 0xAA
        let level1Groups = group / 0xAA
        let level1Overhead = level1Groups > 0 ? level1Groups + 1 : 0
        return logical + 0x0C + group + (group > 0 ? 1 : 0) + level1Overhead
    }

    static func physicalOffset(_ logical: Int) -> Int {
        physicalBlock(logical) * blockSize
    }

    static func hashEntryOffset(_ logical: Int) -> Int {
        let group = logical / 0xAA
        let index = logical % 0xAA
        let level1Groups = group / 0xAA
        let level1Overhead = level1Groups > 0 ? level1Groups + 1 : 0
        let tableBlock = 0x0B + (group * 0xAB) + (group > 0 ? 1 : 0) + level1Overhead
        return (tableBlock * blockSize) + (index * 0x18)
    }

    static func readUInt24LE(_ data: Data, at o: Int) -> Int {
        Int(data[o]) | (Int(data[o + 1]) << 8) | (Int(data[o + 2]) << 16)
    }

    static func readUInt24BE(_ data: Data, at o: Int) -> Int {
        (Int(data[o]) << 16) | (Int(data[o + 1]) << 8) | Int(data[o + 2])
    }

    static func readUInt16BE(_ data: Data, at o: Int) -> UInt16 {
        (UInt16(data[o]) << 8) | UInt16(data[o + 1])
    }

    static func readUInt32BE(_ data: Data, at o: Int) -> Int {
        (Int(data[o]) << 24) | (Int(data[o + 1]) << 16) | (Int(data[o + 2]) << 8) | Int(data[o + 3])
    }

    public static func parseEntries(from data: Data) throws(Failure) -> [Entry] {
        guard isSTFS(data) else { throw .notSTFS }
        var entries: [Entry] = []
        var offset = fileTableOffset
        var index = 0
        while offset + fileTableEntrySize <= data.count {
            let slice = data[offset..<(offset + fileTableEntrySize)]
            if slice.allSatisfy({ $0 == 0 }) { break }
            let nameFlags = data[offset + 0x28]
            let nameLen = Int(nameFlags & 0x3F)
            if nameLen == 0 || nameLen > 0x28 { break }
            guard let name = String(bytes: data[offset..<(offset + nameLen)], encoding: .ascii) else {
                throw .corrupt
            }
            entries.append(Entry(
                index: index,
                name: name,
                flags: nameFlags,
                blocks: readUInt24LE(data, at: offset + 0x29),
                startBlock: readUInt24LE(data, at: offset + 0x2F),
                parent: readUInt16BE(data, at: offset + 0x32),
                size: readUInt32BE(data, at: offset + 0x34)
            ))
            offset += fileTableEntrySize
            index += 1
        }
        guard entries.contains(where: { $0.name == "default.xex" && !$0.isDirectory }) else {
            throw .missingDefaultXex
        }
        return entries
    }

    public static func readFile(_ entry: Entry, from data: Data) throws(Failure) -> Data {
        var out = Data()
        out.reserveCapacity(entry.size)
        var remaining = entry.size
        var block = entry.startBlock
        var visited = 0
        let consecutive = (entry.flags & 0x40) != 0
        while remaining > 0 {
            guard block != endOfChain, visited <= entry.blocks + 1 else { throw .corrupt }
            let pOff = physicalOffset(block)
            let take = min(blockSize, remaining)
            guard pOff >= 0, pOff + take <= data.count else { throw .corrupt }
            out.append(data[pOff..<(pOff + take)])
            remaining -= take
            visited += 1
            if remaining == 0 { break }
            if consecutive {
                block += 1
            } else {
                let hOff = hashEntryOffset(block) + 0x15
                guard hOff + 3 <= data.count else { throw .corrupt }
                block = readUInt24BE(data, at: hOff)
            }
        }
        return out
    }

    /// Reads `default.xex` from an STFS package and returns its lowercase SHA-256 hex string.
    public static func defaultXexSHA256(from data: Data) throws(Failure) -> String {
        let entries = try parseEntries(from: data)
        guard let xex = entries.first(where: { $0.name == "default.xex" && !$0.isDirectory }) else {
            throw .missingDefaultXex
        }
        let bytes = try readFile(xex, from: data)
        return SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    /// Extracts all files from an STFS package into `destination` (e.g. `<profile>/assets/xbla-world`).
    public static func extract(data: Data, into destination: URL) throws {
        let entries = try parseEntries(from: data)
        let fm = FileManager.default
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)

        func relativePath(for entry: Entry) -> [String] {
            var parts = [entry.name]
            var parent = entry.parent
            var guardCount = 0
            while parent != rootParent, Int(parent) < entries.count, guardCount < 64 {
                let p = entries[Int(parent)]
                parts.insert(p.name, at: 0)
                parent = p.parent
                guardCount += 1
            }
            return parts
        }

        for entry in entries {
            let parts = relativePath(for: entry)
            // Guard against path traversal.
            guard !parts.contains(".."), !parts.contains("") else { continue }
            var url = destination
            for part in parts { url = url.appending(path: part) }
            if entry.isDirectory {
                try fm.createDirectory(at: url, withIntermediateDirectories: true)
            } else {
                try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                let fileData = try readFile(entry, from: data)
                try fileData.write(to: url, options: .atomic)
            }
        }
    }
}

import AppShellUpdates
import NocturneLauncherKit
import SwiftUI

struct InstallPage: View {
    @Environment(AppModel.self) private var model
    let state: InstallState

    var body: some View {
        VStack(spacing: Space.xxl) {
            VStack(spacing: Space.sm) {
                Text(heading)
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                Text(subtitle)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }
            content
        }
        .padding(Space.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var content: some View {
        switch state {
        case .checking, .verifying, .unpacking, .extractingAssets:
            VStack(spacing: Space.md) {
                ProgressView().controlSize(.large)
                Button("Cancel") { model.cancelInstall() }
                    .keyboardShortcut(.cancelAction)
            }
        case .downloading(_, let done, let total):
            VStack(spacing: Space.md) {
                ProgressView(value: Double(done), total: Double(max(total, 1)))
                    .frame(width: 360)
                Text("\(done.formatted(.byteCount(style: .file).locale(.app))) of \(total.formatted(.byteCount(style: .file).locale(.app)))")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
                Button("Cancel") { model.cancelInstall() }
                    .keyboardShortcut(.cancelAction)
            }
        case .failed(let message):
            VStack(spacing: Space.lg) {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
                HStack(spacing: Space.md) {
                    Button("Try Again") { model.install = nil; model.startInstall() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                    Button("Cancel") { model.install = nil }
                        .keyboardShortcut(.cancelAction)
                }
            }
        }
    }

    private var heading: String {
        switch state {
        case .checking: String(localized: "Checking GitHub…")
        case .downloading(let version, _, _): String(localized: "Downloading NocturneRecomp \(version)")
        case .verifying(let version): String(localized: "Verifying NocturneRecomp \(version)")
        case .unpacking(let version): String(localized: "Installing NocturneRecomp \(version)")
        case .extractingAssets: String(localized: "Extracting XBLA Assets…")
        case .failed: String(localized: "Install Failed")
        }
    }

    private var subtitle: String {
        switch state {
        case .checking: String(localized: "Finding the latest macOS release of NocturneRecomp.")
        case .downloading: String(localized: "Fetching the official release image from birabittoh/NocturneRecomp.")
        case .verifying: String(localized: "Checking the image's SHA-256 digest before mounting.")
        case .unpacking: String(localized: "Copying NocturneRecomp.app and bundled MoltenVK runtime.")
        case .extractingAssets: String(localized: "Extracting your verified XBLA package into your isolated profile.")
        case .failed: String(localized: "Your game packages and existing saves were not changed.")
        }
    }
}

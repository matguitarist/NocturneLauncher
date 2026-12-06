import AppKit
import AppTestKit
import NocturneLauncherKit
import SwiftUI

enum Snapshot {
    static func runIfRequested(model: AppModel, openSettings: OpenSettingsAction) {
        guard let run = SnapshotRun.requested(layout: { GridProbes.shared.write(to: $0.path, window: $1) }) else { return }
        Task {
            await run.start()
            await run.shootPages(SidebarItem.allCases.map(\.rawValue)) { model.sidebar = SidebarItem(rawValue: $0)! }

            let savedWelcome = model.welcome
            for (name, state) in [
                ("welcome", WelcomeState.empty),
                ("welcome-ready", WelcomeState.ready),
            ] {
                await run.shoot(name, settle: .seconds(0.8)) {
                    model.sidebar = .play
                    model.forceWelcome = true
                    model.welcome = state
                }
            }
            model.welcome = savedWelcome
            model.forceWelcome = false

            if run.wants("settings") {
                await run.shootSettings(
                    tabs: SettingsTab.allCases.map(\.rawValue),
                    open: { openSettings() },
                    select: { model.settingsTab = SettingsTab(rawValue: $0)! }
                )
            }
            run.finish()
        }
    }
}

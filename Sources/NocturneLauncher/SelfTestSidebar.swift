import AppKit
import AppTestKit
import LauncherKit
import NocturneLauncherKit

extension SelfTest {
    /// A page taller than the smallest window pushes the sidebar under the toolbar. Every page as it opens, then the
    /// welcome, install and Play pages with the most they can show.
    static func checkSidebar(model: AppModel) async {
        let page = model.sidebar
        let profile = Profile(name: "Sidebar", gameVersion: "0.0.1")
        model.context.insert(profile)
        try? model.context.save()
        model.selection = profile.uuid
        for item in SidebarItem.allCases {
            model.sidebar = item
            await checkSidebar(with: "the \(item.rawValue) page")
        }

        model.sidebar = .play
        let welcome = model.welcome
        model.forceWelcome = true
        model.welcome = .failed(.archiveWithoutPackage, "Castlevania - Symphony of the Night (XBLA).zip")
        await checkSidebar(with: "a refused file on the welcome page")
        model.welcome = welcome
        model.forceWelcome = false

        model.install = .failed(GameRelease.Failure.damaged.message)
        await checkSidebar(with: "a failed install")
        model.install = nil

        let latest = model.latestRelease
        let release = GameRelease(version: "99.0", tag: "v99.0", dmgName: "Sample.dmg", dmgURL: URL(fileURLWithPath: "/tmp/Sample.dmg"), size: 1, sha256: "")
        model.latestRelease = UpdateCheck.Latest(release: release, notes: [VersionChanges(tag: "99.0", notes: "- Sample note")])
        model.lastGameFailure = GameFailure(profile: profile.uuid, log: Store.logURL, status: 134, pid: 1, profileFolder: profile.folder)
        model.playFailure = .gameMissing
        await checkSidebar(with: "the Play page with an update and a game that stopped")
        model.latestRelease = latest
        model.lastGameFailure = nil
        model.playFailure = nil

        model.context.delete(profile)
        try? model.context.save()
        model.selection = nil
        model.sidebar = page
    }

    private static func checkSidebar(with what: String) async {
        let sidebar = await SidebarFit.atSmallestSize()
        check("\(what) leaves the sidebar in place", sidebar.fits, sidebar.detail)
    }
}

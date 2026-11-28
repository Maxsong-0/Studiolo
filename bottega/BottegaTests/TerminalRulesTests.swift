// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Foundation
import Testing

/// When a line's terminal can open, how big its drawer is, and when terminals end and what is asked first (T-252).
struct TerminalRulesTests {
    // MARK: Whether one can open

    @Test func opensWhereBothFoldersAre() throws {
        let folder = try Folder()
        defer { folder.remove() }
        let worktree = "\(folder.path)/wt", gitDir = "\(folder.path)/app/.git/worktrees/wt"
        try FileManager.default.createDirectory(atPath: worktree, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: gitDir, withIntermediateDirectories: true)
        #expect(
            TerminalRules.availability(worktree: worktree, gitDir: gitDir, isArchived: false)
                == .ready(worktree: worktree, gitDir: gitDir))
        // Archived comes first, whatever is on disk.
        #expect(TerminalRules.availability(worktree: worktree, gitDir: gitDir, isArchived: true) == .unavailable(TerminalRules.archived))
    }

    @Test func saysWhichFolderIsGone() throws {
        let folder = try Folder()
        defer { folder.remove() }
        let worktree = "\(folder.path)/wt", gitDir = "\(folder.path)/git"
        try FileManager.default.createDirectory(atPath: worktree, withIntermediateDirectories: true)
        #expect(TerminalRules.availability(worktree: worktree, gitDir: gitDir, isArchived: false) == .unavailable(TerminalRules.noGitHere))
        #expect(TerminalRules.availability(worktree: gitDir, gitDir: worktree, isArchived: false) == .unavailable(TerminalRules.notHere))
        #expect(TerminalRules.availability(worktree: "\(folder.path)/x", gitDir: "\(folder.path)/y", isArchived: false) == .unavailable(TerminalRules.notHere))
    }

    /// A link where the worktree was would open the terminal wherever it points.
    @Test func aLinkOrAFileIsNoFolder() throws {
        let folder = try Folder()
        defer { folder.remove() }
        try FileManager.default.createDirectory(atPath: "\(folder.path)/real", withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: "\(folder.path)/link", withDestinationPath: "\(folder.path)/real")
        try folder.write("x", to: "file")
        #expect(TerminalRules.isFolder("\(folder.path)/real"))
        #expect(!TerminalRules.isFolder("\(folder.path)/link"))
        #expect(!TerminalRules.isFolder("\(folder.path)/file"))
        #expect(!TerminalRules.isFolder("\(folder.path)/none"))
        #expect(
            TerminalRules.availability(worktree: "\(folder.path)/link", gitDir: "\(folder.path)/real", isArchived: false)
                == .unavailable(TerminalRules.notHere))
        #expect(
            TerminalRules.availability(worktree: "\(folder.path)/real", gitDir: "\(folder.path)/link", isArchived: false)
                == .unavailable(TerminalRules.noGitHere))
    }

    /// Paths from LMAS are full ones; a relative one would be read against wherever the app happens to be.
    @Test func onlyFullPaths() {
        #expect(TerminalRules.isFolder("/"))
        #expect(!TerminalRules.isFolder("."))
        #expect(!TerminalRules.isFolder("tmp"))
        #expect(!TerminalRules.isFolder(""))
    }

    // MARK: The drawer

    @Test func heightStaysWithinBounds() {
        let tall = 2000.0
        #expect(TerminalRules.height(200, pane: tall) == 200)
        #expect(TerminalRules.height(10, pane: tall) == 140)
        #expect(TerminalRules.height(9000, pane: tall) == 560)
        #expect(TerminalRules.startingHeight == 200)
    }

    /// The page keeps its header and 200 points under it; never less than the least height, even in a short window.
    @Test func heightLeavesThePageRoom() {
        #expect(TerminalRules.height(560, pane: 600) == 600 - 262)
        #expect(TerminalRules.height(300, pane: 600) == 300)
        #expect(TerminalRules.height(560, pane: 300) == 140)
        #expect(TerminalRules.height(150, pane: 412) == 150)
        #expect(TerminalRules.height(500, pane: 402) == 140)
    }

    /// Over the drawer and the gap under it; a pane with no height yet (before its first layout) has none.
    @Test func roomAboveTheDrawer() {
        #expect(TerminalRules.roomAbove(200, pane: 840) == 630)
        #expect(TerminalRules.roomAbove(200, pane: 210) == 0)
        #expect(TerminalRules.roomAbove(140, pane: 0) == 0)
    }

    @Test func newTabsTakeTheLowestNumberFree() {
        #expect(TerminalRules.newTitle(among: []) == "Terminal 1")
        #expect(TerminalRules.newTitle(among: ["Terminal 1"]) == "Terminal 2")
        #expect(TerminalRules.newTitle(among: ["Terminal 2", "test"]) == "Terminal 1")
        #expect(TerminalRules.newTitle(among: ["Terminal 1", "Terminal 3", "build"]) == "Terminal 2")
    }

    @Test func aScriptKeepsToItsTabWhereTheLineWorks() {
        func tab(_ script: String?, _ worktree: String = "/w/a", _ gitDir: String = "/g/a") -> TerminalRules.TabPlace {
            .init(script: script, worktree: worktree, gitDir: gitDir)
        }
        func find(_ name: String, among tabs: [TerminalRules.TabPlace]) -> Int? {
            TerminalRules.tab(forScript: name, worktree: "/w/a", gitDir: "/g/a", among: tabs)
        }
        #expect(find("test", among: [tab(nil), tab("build"), tab("test")]) == 2)
        #expect(find("test", among: [tab(nil), tab("build")]) == nil)
        #expect(find("test", among: []) == nil)
        // A shell tab named like a script is not that script's.
        #expect(find("Terminal 1", among: [tab(nil)]) == nil)
        // Left in another worktree, or pinned to another git folder, it is not the one the user said yes to here (F13).
        #expect(find("test", among: [tab("test", "/w/old")]) == nil)
        #expect(find("test", among: [tab("test", "/w/a", "/g/old")]) == nil)
        #expect(find("test", among: [tab("test", "/w/old"), tab("test")]) == 1)
    }

    // MARK: The button and the drawer

    @Test func theDrawerOpensWhereTheLineWorks() {
        let ready = TerminalRules.Availability.ready(worktree: "/w/a", gitDir: "/g/a")
        let opened = TerminalRules.Drawer(worktree: "/w/a", gitDir: "/g/a", why: nil)
        #expect(TerminalRules.drawer(ready, hasTabs: false) == opened)
        #expect(TerminalRules.drawer(ready, hasTabs: true) == opened)
        #expect(TerminalRules.button(ready, hasTabs: false, isShown: false) == .init(isEnabled: true, help: "Open a terminal in this line's worktree (⌘J)"))
        #expect(TerminalRules.button(ready, hasTabs: true, isShown: true) == .init(isEnabled: true, help: "Hide the terminal (⌘J)"))
    }

    /// With nowhere to open one now, what still runs stays one press away; with nothing running, there is nothing to
    /// put up, and the button says why (F8).
    @Test func whatStillRunsStaysInReach() {
        let away = TerminalRules.Availability.unavailable(TerminalRules.backInQueue)
        #expect(TerminalRules.drawer(away, hasTabs: true) == .init(worktree: nil, gitDir: nil, why: TerminalRules.backInQueue))
        #expect(TerminalRules.drawer(away, hasTabs: false) == nil)
        #expect(TerminalRules.button(away, hasTabs: true, isShown: false) == .init(isEnabled: true, help: "\(TerminalRules.backInQueue) \(TerminalRules.stillRunning)"))
        #expect(TerminalRules.button(away, hasTabs: false, isShown: false) == .init(isEnabled: false, help: TerminalRules.backInQueue))
        // A line with no worktree of its own has no button, unless it has terminals still (state caught up after a reload).
        #expect(TerminalRules.drawer(nil, hasTabs: true) == .init(worktree: nil, gitDir: nil, why: TerminalRules.noWorktreeNow))
        #expect(TerminalRules.drawer(nil, hasTabs: false) == nil)
        #expect(TerminalRules.button(nil, hasTabs: false, isShown: false) == nil)
        #expect(TerminalRules.button(nil, hasTabs: true, isShown: true)?.isEnabled == true)
    }

    /// A press that finds no terminal can open says why, as the button's help would (review R3-F6).
    @Test func aPressThatOpensNothingSaysWhy() {
        #expect(TerminalRules.whyNone(.unavailable(TerminalRules.notHere)) == TerminalRules.notHere)
        #expect(TerminalRules.whyNone(nil) == TerminalRules.noWorktreeNow)
    }

    /// An exited shell's tab gets another only where the line works now (review R2-F1): not with nowhere to, and not in
    /// the worktree it worked in before.
    @Test func anExitedShellStartsAgainOnlyWhereTheLineWorks() {
        let tab = TerminalRules.TabPlace(script: nil, worktree: "/w/a", gitDir: "/g/a")
        func drawer(_ worktree: String?, _ gitDir: String?, why: String? = nil) -> TerminalRules.Drawer {
            .init(worktree: worktree, gitDir: gitDir, why: why)
        }
        #expect(TerminalRules.noRestart(of: tab, in: drawer("/w/a", "/g/a")) == nil)
        #expect(TerminalRules.noRestart(of: tab, in: drawer("/w/b", "/g/a")) == TerminalRules.worksElsewhereNow)
        #expect(TerminalRules.noRestart(of: tab, in: drawer("/w/a", "/g/b")) == TerminalRules.worksElsewhereNow)
        #expect(TerminalRules.noRestart(of: tab, in: drawer(nil, nil, why: TerminalRules.backInQueue)) == TerminalRules.backInQueue)
        #expect(TerminalRules.noRestart(of: tab, in: drawer(nil, nil, why: TerminalRules.notHere)) == TerminalRules.notHere)
        #expect(TerminalRules.noRestart(of: tab, in: nil) == TerminalRules.noWorktreeNow)
        // As the rules make the drawer of a card back in the queue.
        let away = TerminalRules.drawer(.unavailable(TerminalRules.backInQueue), hasTabs: true)
        #expect(TerminalRules.noRestart(of: tab, in: away) == TerminalRules.backInQueue)
    }

    /// A drawer with nothing to show goes down for good: it does not come back up by itself when the line has somewhere
    /// to work again (review R2-F4). One with something to show stays, and none goes down while catching up.
    @Test func onlyADrawerWithNothingToShowIsPutAway() {
        let hasDrawer: (String) -> Bool = { $0 == "line-1" }
        #expect(TerminalRules.drawersToPutAway(["line-2", "line-1", "card-9"], isLive: true, hasDrawer: hasDrawer) == ["card-9", "line-2"])
        #expect(TerminalRules.drawersToPutAway(["line-1"], isLive: true, hasDrawer: hasDrawer).isEmpty)
        #expect(TerminalRules.drawersToPutAway(["line-2"], isLive: false, hasDrawer: hasDrawer).isEmpty)
    }

    @Test func thePageKeepsItsHeaderAndSomeToRead() {
        #expect(TerminalRules.leftForThePage == WindowMeasures.pageHeader + TerminalRules.pageToRead + TerminalRules.gapBelow)
        #expect(WindowMeasures.pageHeader == 52)
    }

    // MARK: Links

    /// A link in what a program printed opens only on the web (F12).
    @Test func onlyWebLinksOpen() {
        #expect(TerminalRules.linkToOpen("https://example.com/a?b=c")?.absoluteString == "https://example.com/a?b=c")
        #expect(TerminalRules.linkToOpen("http://localhost:4317/") != nil)
        #expect(TerminalRules.linkToOpen("HTTPS://EXAMPLE.COM") != nil)
        #expect(TerminalRules.linkToOpen("file:///Applications/Calculator.app") == nil)
        #expect(TerminalRules.linkToOpen("/Applications/Calculator.app") == nil)
        #expect(TerminalRules.linkToOpen("x-apple.systempreferences:com.apple.preference.security") == nil)
        #expect(TerminalRules.linkToOpen("vscode://file/etc/hosts") == nil)
        #expect(TerminalRules.linkToOpen("javascript:alert(1)") == nil)
        #expect(TerminalRules.linkToOpen("https://") == nil)
        #expect(TerminalRules.linkToOpen("https:///path") == nil)
    }

    // MARK: When they end, and what is asked first

    @Test func busyIsACommandOverTheShell() {
        #expect(TerminalRules.isBusy(isRunning: true, foregroundIsTheShell: false))
        #expect(!TerminalRules.isBusy(isRunning: true, foregroundIsTheShell: true))
        #expect(!TerminalRules.isBusy(isRunning: false, foregroundIsTheShell: false))
        #expect(!TerminalRules.isBusy(isRunning: false, foregroundIsTheShell: true))
    }

    /// The kernel is not asked about a shell that has gone.
    @Test func anEndedShellIsNotLookedAt() {
        var asked = false
        let busy = TerminalRules.isBusy(isRunning: false, foregroundIsTheShell: { asked = true; return false }())
        #expect(!busy)
        #expect(!asked)
    }

    @Test func archivedLinesEnd() {
        let archived: Set<String> = ["line-2", "msg-9"]
        #expect(TerminalRules.linesToEnd(["msg-9", "line-1", "line-2"], isLive: true, isArchived: archived.contains) == ["line-2", "msg-9"])
        #expect(TerminalRules.linesToEnd(["line-1"], isLive: true, isArchived: archived.contains).isEmpty)
        #expect(TerminalRules.linesToEnd([String](), isLive: true, isArchived: { _ in true }).isEmpty)
    }

    /// Catching up after a reconnect goes through archives long since undone: nothing ends then (F2).
    @Test func nothingEndsWhileCatchingUp() {
        #expect(TerminalRules.linesToEnd(["line-2"], isLive: false, isArchived: { _ in true }).isEmpty)
    }

    /// Archiving asks first only with a command running; taking a line out of the archive never asks (F2).
    @Test func archivingAsksFirstOnlyWithACommandRunning() {
        #expect(TerminalRules.asksFirst(archiving: true, busy: 1))
        #expect(TerminalRules.asksFirst(archiving: true, busy: 3))
        #expect(!TerminalRules.asksFirst(archiving: true, busy: 0))
        #expect(!TerminalRules.asksFirst(archiving: false, busy: 2))
    }

    @Test func asksBeforeEndingACommand() {
        #expect(TerminalRules.quitQuestion(busy: 0) == nil)
        #expect(TerminalRules.quitQuestion(busy: 1) == "1 terminal is still running a command. Quit anyway?")
        #expect(TerminalRules.quitQuestion(busy: 3) == "3 terminals are still running a command. Quit anyway?")
        #expect(TerminalRules.archiveQuestion(busy: 0) == nil)
        #expect(TerminalRules.archiveQuestion(busy: 1) == "A command is still running in this line's terminal. Archiving the line ends it.")
        #expect(TerminalRules.archiveQuestion(busy: 2) == "Commands are still running in 2 of this line's terminals. Archiving the line ends them.")
        #expect(TerminalRules.closeQuestion == "A command is still running in this tab. Close it anyway?")
    }
}

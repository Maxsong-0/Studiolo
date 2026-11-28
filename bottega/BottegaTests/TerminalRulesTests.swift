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

    @Test func newTabsTakeTheLowestNumberFree() {
        #expect(TerminalRules.newTitle(among: []) == "Terminal 1")
        #expect(TerminalRules.newTitle(among: ["Terminal 1"]) == "Terminal 2")
        #expect(TerminalRules.newTitle(among: ["Terminal 2", "test"]) == "Terminal 1")
        #expect(TerminalRules.newTitle(among: ["Terminal 1", "Terminal 3", "build"]) == "Terminal 2")
    }

    @Test func aScriptKeepsToItsTab() {
        #expect(TerminalRules.tab(forScript: "test", among: [nil, "build", "test"]) == 2)
        #expect(TerminalRules.tab(forScript: "test", among: [nil, "build"]) == nil)
        #expect(TerminalRules.tab(forScript: "test", among: []) == nil)
        // A shell tab named like a script is not that script's.
        #expect(TerminalRules.tab(forScript: "Terminal 1", among: [nil]) == nil)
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
        #expect(TerminalRules.linesToEnd(["msg-9", "line-1", "line-2"], isArchived: archived.contains) == ["line-2", "msg-9"])
        #expect(TerminalRules.linesToEnd(["line-1"], isArchived: archived.contains).isEmpty)
        #expect(TerminalRules.linesToEnd([String](), isArchived: { _ in true }).isEmpty)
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

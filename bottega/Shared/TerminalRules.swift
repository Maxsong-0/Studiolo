// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Foundation

// What decides a line's terminals (T-252): whether one can open, how big the drawer is, which tab a script runs in,
// when they end and what is asked first. The terminals themselves (`LineTerminals`) only do what this says.

enum TerminalRules {
    enum Availability: Equatable, Sendable {
        case ready(worktree: String, gitDir: String)
        /// Why not, for the button's help.
        case unavailable(String)
    }

    // MARK: Whether one can open

    static let archived = "Archived lines have no terminal. Take the line out of the archive first."
    static let settingUp = "The line's worktree is still being set up."
    static let noGitFolder =
        "LMAS did not say where this card's git folder is, so git in a terminal could not be kept to it. Cards from before it said so have no terminal."
    static let notHere = "The worktree is not on this Mac any more."
    static let noGitHere = "The worktree's git folder is not on this Mac any more."

    static func couldNotSetUp(_ why: String) -> String { "The line's worktree could not be set up: \(why)" }

    /// A line LMAS gave a worktree to: archived, it has none; otherwise both folders have to be here.
    static func availability(worktree: String, gitDir: String, isArchived: Bool) -> Availability {
        if isArchived { return .unavailable(archived) }
        guard isFolder(worktree) else { return .unavailable(notHere) }
        guard isFolder(gitDir) else { return .unavailable(noGitHere) }
        return .ready(worktree: worktree, gitDir: gitDir)
    }

    /// A folder at a full path, itself and not a link to one: a link in its place would open the terminal wherever
    /// it pointed.
    static func isFolder(_ path: String) -> Bool {
        guard path.hasPrefix("/") else { return false }
        var info = stat()
        return lstat(path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
    }

    // MARK: The drawer

    static let heights: ClosedRange<Double> = 140...560
    static let startingHeight = 200.0
    /// What the drawer leaves of the main pane: its header, enough of the page to read, and the gap under the drawer.
    static let leftForThePage = 52.0 + 200 + 10

    /// The height asked for, within what the drawer may be and what the pane has room for.
    static func height(_ asked: Double, pane: Double) -> Double {
        let room = max(heights.lowerBound, pane - leftForThePage)
        return min(room, min(heights.upperBound, max(heights.lowerBound, asked)))
    }

    /// A new shell's tab: the lowest number no tab has.
    static func newTitle(among titles: [String]) -> String {
        let taken = Set(titles)
        var number = 1
        while taken.contains("Terminal \(number)") { number += 1 }
        return "Terminal \(number)"
    }

    /// The tab a script ran in, while it is open: running it again starts it over there.
    static func tab(forScript name: String, among scripts: [String?]) -> Int? {
        scripts.firstIndex { $0 == name }
    }

    // MARK: When they end, and what is asked first

    /// Running a command: the shell is there and something else has the terminal (`TerminalSession`
    /// `foregroundJobIsTheShell`). At its prompt, ending it loses nothing.
    static func isBusy(isRunning: Bool, foregroundIsTheShell: @autoclosure () -> Bool) -> Bool {
        isRunning && !foregroundIsTheShell()
    }

    /// The lines whose terminals end: those LMAS says are archived now, from here or from anywhere else.
    static func linesToEnd(_ lines: some Sequence<String>, isArchived: (String) -> Bool) -> [String] {
        lines.filter(isArchived).sorted()
    }

    static func quitQuestion(busy: Int) -> String? {
        switch busy {
        case ..<1: nil
        case 1: "1 terminal is still running a command. Quit anyway?"
        default: "\(busy) terminals are still running a command. Quit anyway?"
        }
    }

    static let closeQuestion = "A command is still running in this tab. Close it anyway?"

    static func archiveQuestion(busy: Int) -> String? {
        switch busy {
        case ..<1: nil
        case 1: "A command is still running in this line's terminal. Archiving the line ends it."
        default: "Commands are still running in \(busy) of this line's terminals. Archiving the line ends them."
        }
    }
}

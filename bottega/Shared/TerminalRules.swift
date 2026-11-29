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
    static let backInQueue = "The card is back in the queue. Its worktree is kept, and a terminal opens there again once it starts."
    /// A line with terminals still running and, now, nowhere to open another.
    static let noWorktreeNow = "This line has no worktree now."
    static let stillRunning = "Its terminals still run: ⌘J shows them."
    /// A tab left where the line worked before.
    static let worksElsewhereNow = "The line works in another worktree now: + opens a terminal there."

    static func couldNotSetUp(_ why: String) -> String { "The line's worktree could not be set up: \(why)" }

    /// A line LMAS gave a worktree to: archived, it has none; otherwise both folders have to be here.
    static func availability(worktree: String, gitDir: String, isArchived: Bool) -> Availability {
        if isArchived { return .unavailable(archived) }
        guard isFolder(worktree) else { return .unavailable(notHere) }
        guard isFolder(gitDir) else { return .unavailable(noGitHere) }
        return .ready(worktree: worktree, gitDir: gitDir)
    }

    /// The open line's drawer: where a new tab opens, or, when none can now, why; what it has still running is in it
    /// either way, so a terminal is never left running out of sight (review F8). nil: no drawer to put up.
    struct Drawer: Equatable, Sendable {
        let worktree: String?
        let gitDir: String?
        let why: String?
    }

    static func drawer(_ availability: Availability?, hasTabs: Bool) -> Drawer? {
        switch availability {
        case .ready(let worktree, let gitDir)?: Drawer(worktree: worktree, gitDir: gitDir, why: nil)
        case .unavailable(let why)?: hasTabs ? Drawer(worktree: nil, gitDir: nil, why: why) : nil
        case nil: hasTabs ? Drawer(worktree: nil, gitDir: nil, why: noWorktreeNow) : nil
        }
    }

    /// Why no terminal opens, for a press that finds none can.
    static func whyNone(_ availability: Availability?) -> String {
        if case .unavailable(let why)? = availability { return why }
        return noWorktreeNow
    }

    /// The header's terminal button: there for a line with a worktree, or with terminals still running; pressed, it
    /// does something only when there is a drawer to put up. Its help says what, or why not.
    struct Button: Equatable, Sendable {
        let isEnabled: Bool
        let help: String
    }

    static func button(_ availability: Availability?, hasTabs: Bool, isShown: Bool) -> Button? {
        guard let drawer = drawer(availability, hasTabs: hasTabs) else {
            guard case .unavailable(let why)? = availability else { return nil }
            return Button(isEnabled: false, help: why)
        }
        if let why = drawer.why { return Button(isEnabled: true, help: "\(why) \(stillRunning)") }
        return Button(isEnabled: true, help: isShown ? "Hide the terminal (⌘J)" : "Open a terminal in this line's worktree (⌘J)")
    }

    /// Why a tab whose shell has exited gets no other in its place; nil, it does. Only where the line works now: not with
    /// nowhere to (review R2-F1), and not where it worked before, so a shell never starts in another folder than the one
    /// its tab was opened in.
    static func noRestart(of tab: TabPlace, in drawer: Drawer?) -> String? {
        guard let drawer, let worktree = drawer.worktree, let gitDir = drawer.gitDir else { return drawer?.why ?? noWorktreeNow }
        return tab.worktree == worktree && tab.gitDir == gitDir ? nil : worksElsewhereNow
    }

    /// The drawers put away: those of lines with none to show now (`drawer`), so that none comes back up by itself once
    /// its line has somewhere to work again (review R2-F4). Not while catching up, as with `linesToEnd`.
    static func drawersToPutAway(_ shown: some Sequence<String>, isLive: Bool, hasDrawer: (String) -> Bool) -> [String] {
        guard isLive else { return [] }
        return shown.filter { !hasDrawer($0) }.sorted()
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
    /// Between the drawer and the main pane's bottom edge.
    static let gapBelow = 10.0
    /// Of the page above the drawer, at the least: enough to read.
    static let pageToRead = 200.0
    /// What the drawer leaves of the main pane: its header, enough of the page to read, and the gap under the drawer.
    static let leftForThePage = WindowMeasures.pageHeader + pageToRead + gapBelow

    /// From the drawer's top up to the main pane's, which what stands over the page above the drawer has.
    static func roomAbove(_ drawer: Double, pane: Double) -> Double {
        max(0, pane - gapBelow - drawer)
    }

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

    /// A tab as the rules see it: the script it was opened for, and where it runs.
    struct TabPlace: Equatable, Sendable {
        let script: String?
        let worktree: String
        let gitDir: String
    }

    /// The tab a script ran in, while it is open and where the line works now: running it again starts it over there.
    /// One left in another worktree is not it: the command the user said yes to there is for here (review F13).
    static func tab(forScript name: String, worktree: String, gitDir: String, among tabs: [TabPlace]) -> Int? {
        tabs.firstIndex { $0.script == name && $0.worktree == worktree && $0.gitDir == gitDir }
    }

    /// A link a program printed, clicked: opened only on the web, http or https to a host. The output can be any file
    /// an agent wrote, so a link to a file, an app or its own scheme is not followed (review F12).
    static func linkToOpen(_ link: String) -> URL? {
        guard let url = URL(string: link), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host(), !host.isEmpty
        else { return nil }
        return url
    }

    // MARK: When they end, and what is asked first

    /// Running a command: the shell is there and something else has the terminal (`TerminalSession`
    /// `foregroundJobIsTheShell`). At its prompt, ending it loses nothing.
    static func isBusy(isRunning: Bool, foregroundIsTheShell: @autoclosure () -> Bool) -> Bool {
        isRunning && !foregroundIsTheShell()
    }

    /// The lines whose terminals end: those LMAS says are archived now, from here or from anywhere else. Only once
    /// events are how things are: catching up after a reconnect goes through archives long since undone.
    static func linesToEnd(_ lines: some Sequence<String>, isLive: Bool, isArchived: (String) -> Bool) -> [String] {
        guard isLive else { return [] }
        return lines.filter(isArchived).sorted()
    }

    /// Archiving a line asks first while a command runs in one of its terminals (`archiveQuestion`).
    static func asksFirst(archiving: Bool, busy: Int) -> Bool {
        archiving && archiveQuestion(busy: busy) != nil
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

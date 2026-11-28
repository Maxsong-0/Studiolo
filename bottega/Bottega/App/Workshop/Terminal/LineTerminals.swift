// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import AppKit
import BottegaKit
import Observation

/// Every line's terminals, while the app is open (T-252). By line, as the sidebar lists them: two lines straight to
/// the same agent share its worktree and have a drawer each. Putting a drawer away, or going to another line, leaves
/// what runs in it running; archiving the line ends it, and so does quitting (`TerminalRules`).
@MainActor @Observable
final class LineTerminals {
    private(set) var tabs: [String: [LineTerminal]] = [:]
    private var selection: [String: UUID] = [:]
    /// Lines whose drawer is up. For this run only.
    private(set) var shown: Set<String> = []
    /// The tab that takes the keyboard once it is in its window.
    var wantsFocus: UUID?
    /// The drawer's height, the same for every line; kept on this Mac.
    var height: Double { didSet { UserDefaults.standard.set(height, forKey: Self.heightKey) } }
    /// What the user said yes to (`ScriptApprovals`): in memory only.
    @ObservationIgnored private var approvals = ScriptApprovals()

    private static let heightKey = "terminal.height"

    init() {
        let saved = UserDefaults.standard.double(forKey: Self.heightKey)
        height = TerminalRules.heights.contains(saved) ? saved : TerminalRules.startingHeight
    }

    func tabs(of line: String) -> [LineTerminal] { tabs[line] ?? [] }

    func selected(in line: String) -> LineTerminal? {
        let list = tabs(of: line)
        return list.first { $0.id == selection[line] } ?? list.last
    }

    func select(_ tab: LineTerminal) {
        selection[tab.line] = tab.id
        wantsFocus = tab.id
    }

    func isShown(_ line: String) -> Bool { shown.contains(line) }

    /// Up with a shell in it the first time; put away with everything in it still running. With nowhere to open one
    /// (`place` nil: a card back in the queue, say), up only with what the line still has running.
    func toggle(_ line: String, at place: Workplace?) {
        if shown.contains(line) { hide(line) } else { show(line, at: place) }
    }

    func show(_ line: String, at place: Workplace?) {
        if let tab = selected(in: line) {
            shown.insert(line)
            wantsFocus = tab.id
        } else if let place {
            open(line, at: place)
        }
    }

    func hide(_ line: String) { shown.remove(line) }

    /// A new tab, up front, in the drawer it opens.
    @discardableResult func open(_ line: String, at place: Workplace, script: WorktreeScript? = nil) -> LineTerminal {
        let title = script?.name ?? TerminalRules.newTitle(among: tabs(of: line).map { $0.title })
        let tab = LineTerminal(
            line: line, worktree: place.worktree, gitDir: place.gitDir, title: title, script: script?.name,
            command: script?.command)
        tabs[line, default: []].append(tab)
        shown.insert(line)
        select(tab)
        return tab
    }

    /// Another shell where this one was, by the same name and for the same script; with a command, the script run
    /// again. Whether it may start there is the caller's to ask first (`noRestart`; `run` has it from the tab it picks).
    func restart(_ tab: LineTerminal, command: String? = nil) {
        tab.end()
        let fresh = LineTerminal(
            line: tab.line, worktree: tab.worktree, gitDir: tab.gitDir, title: tab.title, script: tab.script,
            command: command)
        if let index = tabs[tab.line]?.firstIndex(where: { $0.id == tab.id }) {
            tabs[tab.line]?[index] = fresh
        } else {
            tabs[tab.line, default: []].append(fresh)
        }
        select(fresh)
    }

    /// Asked first with a command running in it (`TerminalDrawer`).
    func close(_ tab: LineTerminal) {
        tab.end()
        tabs[tab.line]?.removeAll { $0.id == tab.id }
        if tabs[tab.line]?.isEmpty == true { tabs[tab.line] = nil }
        if selection[tab.line] == tab.id { selection[tab.line] = tabs[tab.line]?.last?.id }
    }

    /// Every terminal of the line ended, and its drawer forgotten.
    func end(_ line: String) {
        for tab in tabs(of: line) { tab.end() }
        tabs[line] = nil
        selection[line] = nil
        shown.remove(line)
    }

    func endAll() {
        for line in Array(tabs.keys) { end(line) }
    }

    /// LMAS says these lines are archived now, from this Mac or any other.
    func endArchived(isLive: Bool, isArchived: (String) -> Bool) {
        for line in TerminalRules.linesToEnd(Set(tabs.keys).union(shown), isLive: isLive, isArchived: isArchived) { end(line) }
    }

    /// The drawers with nothing to show any more, down (`drawersToPutAway`).
    func putAway(isLive: Bool, hasDrawer: (String) -> Bool) {
        for line in TerminalRules.drawersToPutAway(shown, isLive: isLive, hasDrawer: hasDrawer) { shown.remove(line) }
    }

    /// How many are running a command: the line's, or all of them.
    func busy(in line: String? = nil) -> Int {
        let all = line.map { tabs(of: $0) } ?? tabs.values.flatMap { $0 }
        return all.filter { $0.isBusy }.count
    }

    // MARK: Scripts

    /// A script's row was pressed: the file is read again, and it runs only if the user said yes to that command in
    /// that worktree since the app opened (`ScriptStep`).
    func press(_ name: String, in line: String, at place: Workplace, isHuman: Bool) -> ScriptStep.Outcome {
        let reading = WorktreeScripts.read(in: place.worktree)
        let outcome = ScriptStep.pressed(name, in: reading, worktree: place.worktree, approvals: approvals, isHuman: isHuman)
        if case .start(let script) = outcome { run(script, in: line, at: place) }
        return outcome
    }

    /// Run on the confirmation that showed `script`'s command as the file in `seen` has it; `place` is where the line
    /// works as of the press.
    func confirm(
        _ script: WorktreeScript, seenIn seen: Workplace, in line: String, at place: Workplace?, isHuman: Bool
    ) -> ScriptStep.Outcome {
        let outcome = ScriptStep.confirmed(
            script, seenIn: seen.worktree, worktree: place?.worktree, approvals: &approvals, isHuman: isHuman)
        if case .start(let script) = outcome, let place { run(script, in: line, at: place) }
        return outcome
    }

    /// In its own tab: the one it ran in last here, started over, or a new one.
    private func run(_ script: WorktreeScript, in line: String, at place: Workplace) {
        let list = tabs(of: line)
        if let index = TerminalRules.tab(
            forScript: script.name, worktree: place.worktree, gitDir: place.gitDir, among: list.map(\.tabPlace)) {
            restart(list[index], command: script.command)
        } else {
            open(line, at: place, script: script)
        }
        shown.insert(line)
    }
}

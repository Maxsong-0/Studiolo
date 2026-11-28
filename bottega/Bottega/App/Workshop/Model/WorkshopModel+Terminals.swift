// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import BottegaKit

// The open line's terminal (T-252): which lines have one, and the header button, ⌘J and ⌘K that put it up.

extension WorkshopModel {
    /// nil for a line that is not the user's own to an agent, nor a card's (the dispatcher's, the planner's, letters
    /// between agents): it has no terminal button. Otherwise whether its terminal opens, and if not, why.
    func terminalAvailability(of id: String) -> TerminalRules.Availability? {
        guard let line = state.threads[id] else { return nil }
        let isArchived = state.arrangement(of: id).isArchived
        func unavailable(_ why: String) -> TerminalRules.Availability { .unavailable(isArchived ? TerminalRules.archived : why) }
        switch state.workplace(of: line) {
        case .none: return nil
        case .at(let place): return TerminalRules.availability(worktree: place.worktree, gitDir: place.gitDir, isArchived: isArchived)
        case .settingUp: return unavailable(TerminalRules.settingUp)
        case .failed(let why): return unavailable(TerminalRules.couldNotSetUp(UntrustedText.line(why.text, limit: 200)))
        case .noGitFolder: return unavailable(TerminalRules.noGitFolder)
        case .backInQueue: return unavailable(TerminalRules.backInQueue)
        }
    }

    /// The line's drawer as the rules have it: where a new tab opens, or why none can while some still run.
    private func drawer(of line: String) -> TerminalRules.Drawer? {
        TerminalRules.drawer(terminalAvailability(of: line), hasTabs: !terminals.tabs(of: line).isEmpty)
    }

    private var openLineDrawer: (line: String, drawer: TerminalRules.Drawer)? {
        guard let id = page.line, let found = drawer(of: id) else { return nil }
        return (id, found)
    }

    /// Where the line's new terminals open, when they can: as of now, the folders looked at again. What opens one asks
    /// this when it is pressed, not what the window last drew.
    func terminalPlace(of line: String) -> Workplace? {
        drawer(of: line).flatMap { Self.place(of: $0) }
    }

    /// The open line's drawer, when it is up: where new tabs open, or why none can.
    var terminalDrawer: (line: String, place: Workplace?, why: String?)? {
        guard let open = openLineDrawer, terminals.isShown(open.line) else { return nil }
        return (open.line, Self.place(of: open.drawer), open.drawer.why)
    }

    /// ⌘J and the header's button put a drawer up or away.
    var canToggleTerminal: Bool { openLineDrawer != nil }

    func toggleTerminal() {
        guard let id = page.line else { return }
        guard let open = openLineDrawer else { return sayWhyNoTerminal(in: id) }
        terminals.toggle(open.line, at: Self.place(of: open.drawer))
    }

    /// Another tab in the line's drawer.
    func newTerminal(in line: String) {
        guard let place = terminalPlace(of: line) else { return sayWhyNoTerminal(in: line) }
        terminals.open(line, at: place)
    }

    /// Why a tab whose shell has exited gets no other in its place; nil, it does.
    func noRestart(of tab: LineTerminal) -> String? {
        TerminalRules.noRestart(of: tab.tabPlace, in: drawer(of: tab.line))
    }

    func restartTerminal(_ tab: LineTerminal) {
        if let why = noRestart(of: tab) { return sayNoTerminal(why) }
        terminals.restart(tab)
    }

    func sayWhyNoTerminal(in line: String) {
        sayNoTerminal(TerminalRules.whyNone(terminalAvailability(of: line)))
    }

    /// A button can be pressed that the window drew while it still did something: the worktree's folder went since, say,
    /// and no event said so. Then it says why it does nothing.
    private func sayNoTerminal(_ why: String) {
        notice = Why(code: "terminal", text: why)
    }

    func closeTerminal(_ tab: LineTerminal) {
        terminals.close(tab)
        putAwayEmptyDrawers()
    }

    /// The drawers of lines with nothing running and nowhere to open a terminal, down; not while catching up.
    func putAwayEmptyDrawers() {
        terminals.putAway(isLive: isLive) { drawer(of: $0) != nil }
    }

    private static func place(of drawer: TerminalRules.Drawer) -> Workplace? {
        guard let worktree = drawer.worktree, let gitDir = drawer.gitDir else { return nil }
        return Workplace(worktree: worktree, gitDir: gitDir)
    }
}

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

    /// The open line's drawer as the rules have it: where a new tab opens, or why none can while some still run.
    private var openLineDrawer: (line: String, drawer: TerminalRules.Drawer)? {
        guard let id = page.line,
              let drawer = TerminalRules.drawer(terminalAvailability(of: id), hasTabs: !terminals.tabs(of: id).isEmpty)
        else { return nil }
        return (id, drawer)
    }

    /// Where the open line's new terminals open, when they can.
    var terminalPlace: Workplace? {
        openLineDrawer.flatMap { Self.place(of: $0.drawer) }
    }

    /// The open line's drawer, when it is up: where new tabs open, or why none can.
    var terminalDrawer: (line: String, place: Workplace?, why: String?)? {
        guard let open = openLineDrawer, terminals.isShown(open.line) else { return nil }
        return (open.line, Self.place(of: open.drawer), open.drawer.why)
    }

    /// ⌘J and the header's button put a drawer up or away.
    var canToggleTerminal: Bool { openLineDrawer != nil }

    func toggleTerminal() {
        guard let open = openLineDrawer else { return }
        terminals.toggle(open.line, at: Self.place(of: open.drawer))
    }

    func newTerminal() {
        guard let id = page.line, let place = terminalPlace else { return }
        terminals.open(id, at: place)
    }

    private static func place(of drawer: TerminalRules.Drawer) -> Workplace? {
        guard let worktree = drawer.worktree, let gitDir = drawer.gitDir else { return nil }
        return Workplace(worktree: worktree, gitDir: gitDir)
    }
}

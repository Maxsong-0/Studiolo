// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import BottegaKit

// The open line's terminal (T-252): which lines have one, and the header button, ⌘J and ⌘K that put it up.

extension WorkshopModel {
    /// nil for a line with no worktree of its own (the dispatcher's, the planner's, letters between agents): it has
    /// no terminal button. Otherwise whether its terminal opens, and if not, why.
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
        }
    }

    /// Where the open line's terminal runs, when it can.
    var terminalPlace: Workplace? {
        guard let id = page.line, case .ready(let worktree, let gitDir) = terminalAvailability(of: id) else { return nil }
        return Workplace(worktree: worktree, gitDir: gitDir)
    }

    /// The open line's drawer, when it is up.
    var terminalDrawer: (line: String, place: Workplace)? {
        guard let id = page.line, terminals.isShown(id), let place = terminalPlace else { return nil }
        return (id, place)
    }

    func toggleTerminal() {
        guard let id = page.line, let place = terminalPlace else { return }
        terminals.toggle(id, at: place)
    }

    func newTerminal() {
        guard let id = page.line, let place = terminalPlace else { return }
        terminals.open(id, at: place)
    }
}

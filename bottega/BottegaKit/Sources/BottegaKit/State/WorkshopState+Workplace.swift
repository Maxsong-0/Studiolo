// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.

// Where a line's agent works, for the terminal Bottega opens there on this Mac (vault Bottega-6 D7, Bottega-8 A3). The
// terminal does not go through LMAS: LMAS only says where the worktree is and where its own git folder is.

/// A worktree LMAS made for an agent, and the worktree's own git folder: the one LMAS keeps the agent from writing,
/// which the terminal pins git to.
public struct Workplace: Equatable, Sendable {
    public let worktree: String
    public let gitDir: String

    public init(worktree: String, gitDir: String) {
        self.worktree = worktree
        self.gitDir = gitDir
    }

    /// The worktree folder's own name, as the terminal's header says it.
    public var name: String {
        worktree.split(separator: "/").last.map(String.init) ?? worktree
    }
}

/// Whether a line has a worktree to open a terminal in, and if not, why not.
public enum WorkplaceAnswer: Equatable, Sendable {
    case at(Workplace)
    /// Not the user's own line to an agent, nor a card's: the dispatcher's, the Planner's, letters between agents and
    /// those LMAS writes to one.
    case none
    /// A direct line LMAS is still setting up.
    case settingUp
    /// A direct line LMAS could not set up.
    case failed(Why)
    /// A card that started before LMAS said where its worktree's git folder is: git cannot be pinned there.
    case noGitFolder(worktree: String)
    /// A card back in the queue: its worktree is kept and comes back when it starts again, but nobody works in it now.
    case backInQueue
}

extension WorkshopState {
    /// A card's line: where the card works. Otherwise only the user's own line to an agent (Bottega-6 D7: direct lines
    /// and task cards): where the direct line, or the card, of the agent it went to works.
    public func workplace(of thread: Line) -> WorkplaceAnswer {
        if let card = cardsByTask[thread.id].flatMap({ cards[$0] }) {
            // Never another card of the same agent's while this one waits.
            guard let work = card.work else { return .backInQueue }
            return Self.workplace(of: work)
        }
        // Letters between agents, and those LMAS writes to one, are no line of the user's to an agent (review F1).
        guard kind(of: thread) == .direct, let first = thread.messages.first.flatMap({ messages[$0] }) else { return .none }
        if let line = directLines[first.to] {
            if let place = line.place { return .at(Workplace(worktree: place.worktree, gitDir: place.gitDir)) }
            if let failure = line.failure { return .failed(failure.why) }
            return .settingUp
        }
        if let work = cardWork(of: first.to) { return Self.workplace(of: work) }
        return .none
    }

    private static func workplace(of work: Card.Work) -> WorkplaceAnswer {
        guard let gitDir = work.gitDir else { return .noGitFolder(worktree: work.worktree) }
        return .at(Workplace(worktree: work.worktree, gitDir: gitDir))
    }

    /// The work of the card this session is the agent of, as it last started.
    private func cardWork(of session: String) -> Card.Work? {
        cards.values.compactMap(\.work).filter { $0.worker == session }.max { ($0.at, $0.task) < ($1.at, $1.task) }
    }
}

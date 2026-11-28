// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Testing
@testable import BottegaKit

/// Where a line's terminal opens (vault Bottega-6 D7, Bottega-8 A3): the worktree LMAS made for the line's agent, and
/// that worktree's own git folder, which the terminal pins git to.
struct WorkplaceTests {
    private func state(_ events: [Event]...) throws -> WorkshopState {
        var state = WorkshopState()
        for (index, events) in events.enumerated() {
            let seq = UInt64(index + 1)
            try state.apply(Record(seq: seq, through: seq, events: events))
        }
        return state
    }

    private func letter(_ id: String, from: String, to: String, kind: String = "task") -> Event {
        .messageQueued(
            .init(
                message: .init(
                    id: id, from: from, to: to, kind: kind, thread: id, hop: 0, replyTo: nil, task: nil, body: id,
                    files: nil, atMs: 1, device: from == "user" ? "device-1" : nil)))
    }

    private func opened(_ line: String) -> Event {
        .lineOpened(.init(line: line, project: "studio", vendor: "codex", role: "coder", model: nil, effort: nil, atMs: 1))
    }

    private func line(_ id: String, in state: WorkshopState) throws -> Line { try #require(state.threads[id]) }

    // MARK: As recorded

    @Test func aDirectLineWorksWhereLMASMadeItsWorktree() throws {
        let state = try Fixtures.state()
        let place = Workplace(worktree: "/Users/max/lmas-lines/line-1", gitDir: "/Users/max/studio/.git/worktrees/line-1")
        #expect(state.workplace(of: try line("msg-13", in: state)) == .at(place))
        // A letter LMAS wrote to the line's agent starts a line of its own: the agent still works in the same place.
        #expect(state.workplace(of: try line("msg-14", in: state)) == .at(place))
        #expect(place.name == "line-1")
    }

    @Test func aDirectLineThatCouldNotBeSetUpHasNone() throws {
        let state = try Fixtures.state()
        guard case .failed(let why) = state.workplace(of: try line("msg-15", in: state)) else {
            Issue.record("line-2 failed to be set up")
            return
        }
        #expect(why.code == "not_prepared")
    }

    @Test func aCardWorksInItsWorktree() throws {
        let state = try Fixtures.state()
        #expect(
            state.workplace(of: try line("msg-6", in: state))
                == .at(.init(worktree: "/Users/max/wt/card-2", gitDir: "/Users/max/app/.git/worktrees/card-2")))
    }

    @Test func aCardFromBeforeLMASToldItsGitFolderGetsNoTerminal() throws {
        // A card started before LMAS said where the worktree's git folder is: git cannot be pinned there. (The
        // recording's card-1 is one too, but its task letter sits in the dispatcher's line, so it has no line of its own.)
        let started = Event.cardStarted(
            .init(
                card: "card-old", worker: "coder-old", worktree: "/wt/card-old", branch: "lmas/card-old", base: "b",
                gitDir: nil, freshStart: nil, task: "t-old", atMs: 1))
        let state = try state(
            [started, letter("t-old", from: "dispatcher", to: "coder-old")],
            [letter("m-30", from: Session.coordinator, to: "coder-old")])
        // By the card's task line, and by a letter to the card's agent.
        #expect(state.workplace(of: try line("t-old", in: state)) == .noGitFolder(worktree: "/wt/card-old"))
        #expect(state.workplace(of: try line("m-30", in: state)) == .noGitFolder(worktree: "/wt/card-old"))
    }

    @Test func theDispatchersLineHasNoWorktree() throws {
        let state = try Fixtures.state()
        let lines = state.threads(of: .dispatcher)
        #expect(!lines.isEmpty)
        for line in lines { #expect(state.workplace(of: line) == .none) }
    }

    // MARK: Built here

    @Test func aDirectLineBeingSetUpHasNoneYet() throws {
        let state = try state([opened("line-7"), letter("m-1", from: "user", to: "line-7")])
        #expect(state.workplace(of: try line("m-1", in: state)) == .settingUp)
    }

    @Test func aDirectLineIsThereOnceReady() throws {
        let state = try state(
            [opened("line-7"), letter("m-1", from: "user", to: "line-7")],
            [.lineReady(.init(line: "line-7", worktree: "/w/line-7", gitDir: "/g/line-7", branch: "lmas/line-7", base: "b", atMs: 2))])
        #expect(state.workplace(of: try line("m-1", in: state)) == .at(.init(worktree: "/w/line-7", gitDir: "/g/line-7")))
    }

    @Test func aLetterFromALineAgentCountsToo() throws {
        let state = try state(
            [opened("line-7")],
            [.lineReady(.init(line: "line-7", worktree: "/w/line-7", gitDir: "/g/line-7", branch: "lmas/line-7", base: "b", atMs: 2))],
            [letter("m-2", from: "line-7", to: "reviewer-1", kind: "question")])
        #expect(state.workplace(of: try line("m-2", in: state)) == .at(.init(worktree: "/w/line-7", gitDir: "/g/line-7")))
    }

    @Test func betweenAgentsWithNoWorktreeHasNone() throws {
        let state = try state([letter("m-3", from: "planner", to: "dispatcher")])
        #expect(state.workplace(of: try line("m-3", in: state)) == .none)
    }

    @Test func aCardsWorkerCountsLikeItsTask() throws {
        // A reminder LMAS sends the card's agent starts its own line; the agent works where the card does.
        let state = try Fixtures.state()
        guard let card = state.cards["card-2"], let worker = card.work?.worker else {
            Issue.record("card-2 has started")
            return
        }
        var built = state
        let next = built.through + 1
        try built.apply(Record(seq: next, through: next, events: [letter("m-9", from: Session.coordinator, to: worker)]))
        #expect(
            built.workplace(of: try line("m-9", in: built))
                == .at(.init(worktree: "/Users/max/wt/card-2", gitDir: "/Users/max/app/.git/worktrees/card-2")))
    }

    @Test func aWorkerOnTwoCardsWorksWhereItStartedLast() throws {
        // By when each started, not by the order the events came in.
        func started(_ card: String, at: UInt64) -> Event {
            .cardStarted(
                .init(
                    card: card, worker: "coder-x", worktree: "/wt/\(card)", branch: "lmas/\(card)", base: "b",
                    gitDir: "/git/\(card)", freshStart: nil, task: "t-\(card)", atMs: at))
        }
        let state = try state(
            [started("card-a", at: 2), started("card-b", at: 1)], [letter("m-20", from: Session.coordinator, to: "coder-x")])
        #expect(
            state.workplace(of: try line("m-20", in: state)) == .at(.init(worktree: "/wt/card-a", gitDir: "/git/card-a")))
    }

    @Test func theNameIsTheFoldersOwn() {
        #expect(Workplace(worktree: "/a/b/card-12-backoff", gitDir: "/g").name == "card-12-backoff")
        #expect(Workplace(worktree: "/a/b/card-12/", gitDir: "/g").name == "card-12")
        #expect(Workplace(worktree: "plain", gitDir: "/g").name == "plain")
    }
}

// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.

// A project script runs only once the user has seen its command and said yes by hand (vault Bottega-6 D7). A yes holds
// for that command, byte for byte, in that worktree, while the app stays open (user 2026-11-27): it is kept in memory
// and nowhere else.

/// What the user said yes to since the app opened.
struct ScriptApprovals: Sendable {
    /// Bytes, not strings: Swift's `==` takes the two ways of writing é for one, and the shell does not.
    private struct Key: Hashable, Sendable {
        let worktree: [UInt8]
        let command: [UInt8]

        init(_ command: String, _ worktree: String) {
            self.worktree = Array(worktree.utf8)
            self.command = Array(command.utf8)
        }
    }

    private var approved: Set<Key> = []

    func isApproved(_ command: String, in worktree: String) -> Bool { approved.contains(Key(command, worktree)) }

    mutating func approve(_ command: String, in worktree: String) { approved.insert(Key(command, worktree)) }
}

/// What comes of pressing a script, and of pressing Run on its confirmation.
enum ScriptStep {
    enum Outcome: Equatable, Sendable {
        /// Show the command as it is and ask.
        case confirm(WorktreeScript)
        /// Run exactly this.
        case start(WorktreeScript)
        /// The press did not come from the user's hands.
        case refused
        /// The line works in another worktree than the one the command was shown for, or in none.
        case moved
        /// The file no longer lists it.
        case gone
        case unreadable(file: String, WorktreeScripts.Problem)
    }

    /// A script's row was pressed: what the file says now decides, not what the list showed when it opened.
    static func pressed(
        _ name: String, in reading: WorktreeScripts.Reading, worktree: String, approvals: ScriptApprovals, isHuman: Bool
    ) -> Outcome {
        let scripts: [WorktreeScript]
        switch reading {
        case .noFile: return .gone
        case .unreadable(let file, let problem): return .unreadable(file: file, problem)
        case .listed(_, let listed): scripts = listed
        }
        guard let script = scripts.first(where: { $0.name == name }) else { return .gone }
        guard approvals.isApproved(script.command, in: worktree) else { return .confirm(script) }
        return isHuman ? .start(script) : .refused
    }

    /// Run was pressed on the confirmation that showed `script`, from the file in the worktree `seenIn`: that command runs,
    /// the one the user saw, and is said yes to from now on. Only there: the yes was not for the worktree the line has
    /// gone to since (`worktree`; nil, none), whose files are others (review R2-F7).
    static func confirmed(
        _ script: WorktreeScript, seenIn: String, worktree: String?, approvals: inout ScriptApprovals, isHuman: Bool
    ) -> Outcome {
        guard isHuman else { return .refused }
        guard let worktree, worktree == seenIn else { return .moved }
        approvals.approve(script.command, in: worktree)
        return .start(script)
    }
}

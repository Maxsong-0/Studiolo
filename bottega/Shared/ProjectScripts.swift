// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Foundation

// 红灯用的空壳：接口先立起来，用例先红，再换成真的实现。

struct WorktreeScript: Equatable, Sendable, Identifiable {
    let name: String
    let command: String
    let icon: String?

    var id: String { name }
}

enum WorktreeScripts {
    static let fileNames = ["bottega.json", "droppy-code.json"]
    static let largest = 256 * 1024

    enum Problem: Equatable, Sendable { case notAPlainFile, tooBig, notScripts }

    enum Reading: Equatable, Sendable {
        case noFile
        case listed(file: String, [WorktreeScript])
        case unreadable(file: String, Problem)
    }

    static func parse(_ data: Data) -> [WorktreeScript]? { [] }

    static func read(in worktree: String) -> Reading { .noFile }
}

struct ScriptApprovals: Sendable {
    func isApproved(_ command: String, in worktree: String) -> Bool { true }

    mutating func approve(_ command: String, in worktree: String) {}
}

enum ScriptStep {
    enum Outcome: Equatable, Sendable {
        case confirm(WorktreeScript)
        case start(WorktreeScript)
        case refused
        case gone
        case unreadable(file: String, WorktreeScripts.Problem)
    }

    static func pressed(
        _ name: String, in reading: WorktreeScripts.Reading, worktree: String, approvals: ScriptApprovals, isHuman: Bool
    ) -> Outcome {
        .gone
    }

    static func confirmed(_ script: WorktreeScript, worktree: String, approvals: inout ScriptApprovals, isHuman: Bool) -> Outcome {
        .start(script)
    }
}

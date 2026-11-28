// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Foundation

/// Whether all of a script's command has been in view, so its Run may be pressed (security review, 2026-11-28): an
/// agent can put what matters lines below the first, out of the box. It fits in its box, or the box has been scrolled
/// to its end. Every measure says which command it is of: one of the command asked about before counts for nothing,
/// and a size of nothing is a layout not done yet, never an answer (review F4).
struct CommandReview: Equatable, Sendable {
    private var command: String?
    private var commandHeight = 0.0
    private var boxHeight = 0.0
    private var hasSeenTheEnd = false

    /// How tall the command is, all of it.
    mutating func measured(command height: Double, of command: String) {
        begin(command)
        if height > 0 { commandHeight = height }
    }

    /// How tall the box that shows it is.
    mutating func measured(box height: Double, of command: String) {
        begin(command)
        if height > 0 { boxHeight = height }
    }

    /// Where the box is scrolled to: how far down, how much it shows, how tall what it shows is.
    mutating func scrolled(offset: Double, visible: Double, content: Double, of command: String) {
        begin(command)
        guard visible > 0, content > 0 else { return }
        if offset + visible >= content - 1 { hasSeenTheEnd = true }
    }

    func canRun(_ command: String) -> Bool {
        guard self.command == command else { return false }
        return hasSeenTheEnd || (commandHeight > 0 && commandHeight <= boxHeight + 0.5)
    }

    private mutating func begin(_ command: String) {
        guard self.command != command else { return }
        self = CommandReview()
        self.command = command
    }
}

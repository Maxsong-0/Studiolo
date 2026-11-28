// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Foundation

/// Whether all of a script's command has been in view, so its Run may be pressed (security review, 2026-11-28): an
/// agent can put what matters lines below the first, out of the box. It fits in its box, or the box has been scrolled
/// to its end. Every measure says which command it is of: one of the command asked about before counts for nothing,
/// and a size of nothing is a layout not done yet, never an answer (review F4). Nor is a size on the way to the final
/// one: the end counts as seen only of a command as tall as it is now (review R2-F6).
struct CommandReview: Equatable, Sendable {
    private var command: String?
    private var commandHeight = 0.0
    private var boxHeight = 0.0
    /// How tall the command was when its end was in view.
    private var seenHeight = 0.0
    /// What two heights may differ by and still be one.
    private static let slack = 0.5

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
        // With nothing out of view there is no end to scroll to: a command that fits is `canRun`'s own case.
        guard visible > 0, content > visible + Self.slack else { return }
        if offset + visible >= content - 1 { seenHeight = max(seenHeight, content) }
    }

    func canRun(_ command: String) -> Bool {
        guard self.command == command, commandHeight > 0 else { return false }
        return commandHeight <= boxHeight + Self.slack || seenHeight >= commandHeight - 1
    }

    private mutating func begin(_ command: String) {
        guard self.command != command else { return }
        self = CommandReview()
        self.command = command
    }
}

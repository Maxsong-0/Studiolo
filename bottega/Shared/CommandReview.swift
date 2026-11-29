// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Foundation

/// Whether all of a script's command has been in view, so its Run may be pressed (security review, 2026-11-28): an
/// agent can put what matters lines below the first, out of the box, and as well in the middle as at the end, so it is
/// every part of it that has to have been in the box, not only its last (review R3-F1). Every measure says which command
/// it is of: one of the command asked about before counts for nothing. Nor does one of a layout not done yet, with a size
/// of nothing (review F4) or on the way to its own (review R2-F6).
struct CommandReview: Equatable, Sendable {
    private var command: String?
    private var commandHeight = 0.0
    private var boxHeight = 0.0
    /// The parts of the command the box has shown, down from its top, besides the part it opens on. No two touch.
    private var seen: [ClosedRange<Double>] = []
    /// Two heights, or two edges, this close are one: a layout has fractions that a scroll to its end rounds off. Less
    /// than any line of text, and than the space under the last one.
    private static let slack = 1.0

    /// How tall the command is, all of it.
    mutating func measured(command height: Double, of command: String) {
        begin(command)
        measured(height, as: \.commandHeight)
    }

    /// How tall the box that shows it is.
    mutating func measured(box height: Double, of command: String) {
        begin(command)
        measured(height, as: \.boxHeight)
    }

    /// Where the box is scrolled to: how far down, how much it shows, how tall what it shows is.
    mutating func scrolled(offset: Double, visible: Double, content: Double, of command: String) {
        begin(command)
        // Of the layout as it was measured: no taller a box, no shorter a command. Anything else is on its way there.
        guard offset.isFinite, visible > 0, visible <= boxHeight + Self.slack, content >= commandHeight - Self.slack else { return }
        var shown = offset...(offset + visible)
        seen.removeAll { part in
            guard part.lowerBound <= shown.upperBound + Self.slack, shown.lowerBound <= part.upperBound + Self.slack else { return false }
            shown = min(part.lowerBound, shown.lowerBound)...max(part.upperBound, shown.upperBound)
            return true
        }
        seen.append(shown)
    }

    func canRun(_ command: String) -> Bool {
        guard self.command == command, commandHeight > 0, boxHeight > 0 else { return false }
        // It opens on its top. From there down, as far as it has shown with nothing left out: the parts do not touch, so
        // what goes on from the top is one of them, and the next is past a gap.
        let reached = seen.filter { $0.lowerBound <= boxHeight + Self.slack }.map(\.upperBound).reduce(boxHeight) { max($0, $1) }
        return reached >= commandHeight - Self.slack
    }

    /// What was seen was of the layout before: in another, the same stretch may be other lines.
    private mutating func measured(_ height: Double, as which: WritableKeyPath<CommandReview, Double>) {
        guard height > 0, height.isFinite else { return }
        if abs(height - self[keyPath: which]) > Self.slack { seen = [] }
        self[keyPath: which] = height
    }

    private mutating func begin(_ command: String) {
        guard self.command != command else { return }
        self = CommandReview()
        self.command = command
    }
}

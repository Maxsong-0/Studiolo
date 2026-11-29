// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Testing

/// Run waits until all of a script's command has been in view (security review, 2026-11-28; reviews F4, R2-F6, R3-F1): an
/// agent can put what matters lines below the first, out of the box, in the middle as well as at the end.
struct CommandReviewTests {
    /// 900 tall in a box of 160, as laid out.
    private func long(_ command: String = "long") -> CommandReview {
        var review = CommandReview()
        review.measured(command: 900, of: command)
        review.measured(box: 160, of: command)
        return review
    }

    private func scroll(_ review: inout CommandReview, to offsets: Double..., content: Double = 900, of command: String = "long") {
        for offset in offsets { review.scrolled(offset: offset, visible: 160, content: content, of: command) }
    }

    @Test func aCommandThatFitsCanRunAtOnce() {
        var review = CommandReview()
        review.measured(command: 40, of: "npm test")
        review.measured(box: 40, of: "npm test")
        #expect(review.canRun("npm test"))
    }

    @Test func aLongerOneWaitsForItsEnd() {
        var review = long()
        #expect(!review.canRun("long"))
        // Down to two points short of the end: not yet.
        scroll(&review, to: 0, 150, 300, 450, 600, 738)
        #expect(!review.canRun("long"))
        // To its end (within a point): now.
        scroll(&review, to: 739)
        #expect(review.canRun("long"))
        // Scrolled back up, it has been seen all the same.
        scroll(&review, to: 0)
        #expect(review.canRun("long"))
    }

    /// The end alone is not all of it: what the scroll bar was dragged past has not been seen (R3-F1).
    @Test func whatWasScrolledPastIsNotSeen() {
        var review = long()
        scroll(&review, to: 0, 740)
        #expect(!review.canRun("long"))
        // A stretch in the middle, with more left out on either side of it.
        scroll(&review, to: 400)
        #expect(!review.canRun("long"))
        // The rest, in whatever order: from the end back up, then from the top down.
        scroll(&review, to: 560)
        #expect(!review.canRun("long"))
        scroll(&review, to: 240)
        #expect(!review.canRun("long"))
        scroll(&review, to: 80)
        #expect(!review.canRun("long"))
        scroll(&review, to: 90)
        #expect(!review.canRun("long"))
        scroll(&review, to: 720)
        #expect(review.canRun("long"))
    }

    /// Two stretches a point apart meet; two points apart, a line could be between them.
    @Test func stretchesThatMeetLeaveNothingOut() {
        var review = CommandReview()
        review.measured(command: 320, of: "x")
        review.measured(box: 160, of: "x")
        review.scrolled(offset: 162, visible: 158, content: 320, of: "x")
        #expect(!review.canRun("x"))
        review.scrolled(offset: 161, visible: 158, content: 320, of: "x")
        #expect(review.canRun("x"))

        // In the middle, between two that were scrolled to.
        var middle = CommandReview()
        middle.measured(command: 480, of: "x")
        middle.measured(box: 160, of: "x")
        middle.scrolled(offset: 322, visible: 158, content: 480, of: "x")
        middle.scrolled(offset: 160, visible: 160, content: 480, of: "x")
        #expect(!middle.canRun("x"))
        middle.scrolled(offset: 161, visible: 160, content: 480, of: "x")
        #expect(middle.canRun("x"))
    }

    /// It opens on its top, whether or not the scroll view says so: what is there needs no scroll of its own.
    @Test func theTopIsSeenWhereItOpens() {
        var review = long()
        scroll(&review, to: 3, 140, 290, 440, 590, 740)
        #expect(review.canRun("long"))
    }

    @Test func aPointOverTheBoxHidesNothing() {
        var review = CommandReview()
        review.measured(command: 161.5, of: "long")
        review.measured(box: 160, of: "long")
        #expect(!review.canRun("long"))
        review.scrolled(offset: 1.5, visible: 160, content: 161.5, of: "long")
        #expect(review.canRun("long"))
        var within = CommandReview()
        within.measured(command: 161, of: "long")
        within.measured(box: 160, of: "long")
        #expect(within.canRun("long"))
        // Nor does a report of less of it than the box shows take any of that back.
        within.scrolled(offset: 0, visible: 100, content: 161, of: "long")
        #expect(within.canRun("long"))
    }

    /// Before the layout is done, a size of nothing is no answer: a box not measured yet, or one reported at nothing, is
    /// not one the command fits in, and a scroll of nothing shows nothing.
    @Test func nothingMeasuredIsNotSeen() {
        #expect(!CommandReview().canRun("x"))
        var review = CommandReview()
        review.measured(command: 40, of: "x")
        #expect(!review.canRun("x"))
        review.measured(box: 0, of: "x")
        #expect(!review.canRun("x"))
        // A command under a point tall is none at all, not one in view with no box.
        var tiny = CommandReview()
        tiny.measured(command: 0.5, of: "x")
        #expect(!tiny.canRun("x"))
        var boxOnly = CommandReview()
        boxOnly.measured(box: 160, of: "x")
        #expect(!boxOnly.canRun("x"))
        // A report of nothing in the middle of a layout undoes no measure taken.
        var kept = CommandReview()
        kept.measured(command: 40, of: "x")
        kept.measured(box: 160, of: "x")
        kept.measured(box: 0, of: "x")
        kept.measured(command: 0, of: "x")
        #expect(kept.canRun("x"))
    }

    /// What is no number, or no height, is passed over, and crashes nothing.
    @Test func whatIsNoNumberIsPassedOver() {
        var review = long()
        review.measured(command: .nan, of: "long")
        review.measured(command: .infinity, of: "long")
        review.measured(box: .infinity, of: "long")
        review.measured(box: -5, of: "long")
        for odd in [Double.nan, .infinity, -.infinity] {
            review.scrolled(offset: odd, visible: 160, content: 900, of: "long")
            review.scrolled(offset: 0, visible: odd, content: 900, of: "long")
        }
        review.scrolled(offset: 0, visible: 0, content: 900, of: "long")
        review.scrolled(offset: 0, visible: -160, content: 900, of: "long")
        review.scrolled(offset: 0, visible: 160, content: .nan, of: "long")
        #expect(!review.canRun("long"))
        scroll(&review, to: 0, 150, 300, 450, 600, 740)
        #expect(review.canRun("long"))
    }

    /// Sizes on the way to the final ones are no answer either (R2-F6): all of a command in a box not yet held to its
    /// height is in view of no one.
    @Test func aLayoutOnItsWayShowsNothing() {
        // One line tall before the text is laid out.
        var short = CommandReview()
        short.measured(command: 30, of: "long")
        short.measured(box: 30, of: "long")
        short.scrolled(offset: 0, visible: 30, content: 30, of: "long")
        short.measured(command: 900, of: "long")
        short.measured(box: 160, of: "long")
        #expect(!short.canRun("long"))
        // As tall as the text before the box is held to its height.
        var tall = CommandReview()
        tall.measured(command: 900, of: "long")
        tall.measured(box: 900, of: "long")
        tall.scrolled(offset: 0, visible: 900, content: 900, of: "long")
        tall.measured(box: 160, of: "long")
        #expect(!tall.canRun("long"))
        // The same read late, after the measures.
        var late = long()
        late.scrolled(offset: 0, visible: 900, content: 900, of: "long")
        #expect(!late.canRun("long"))
        // A content shorter than the command is not the command's.
        var shorter = long()
        for offset in [0.0, 150, 300, 450, 600, 740] { shorter.scrolled(offset: offset, visible: 160, content: 898, of: "long") }
        #expect(!shorter.canRun("long"))
        for offset in [0.0, 150, 300, 450, 600, 740] { shorter.scrolled(offset: offset, visible: 160, content: 899, of: "long") }
        #expect(shorter.canRun("long"))
        // Before either has been measured.
        var early = CommandReview()
        early.scrolled(offset: 0, visible: 900, content: 900, of: "long")
        early.measured(command: 900, of: "long")
        early.measured(box: 160, of: "long")
        #expect(!early.canRun("long"))
    }

    /// What was seen was of the layout before: laid out again, to another height or in another box, it is to be seen
    /// again. By less than a point it is the same layout.
    @Test func anotherLayoutIsSeenAgain() {
        var taller = long()
        scroll(&taller, to: 0, 150, 300, 450, 600, 740)
        taller.measured(command: 901, of: "long")
        #expect(taller.canRun("long"))
        taller.measured(command: 890, of: "long")
        #expect(!taller.canRun("long"))

        var other = long()
        scroll(&other, to: 0, 150, 300, 450, 600, 740)
        other.measured(box: 161, of: "long")
        #expect(other.canRun("long"))
        other.measured(box: 120, of: "long")
        #expect(!other.canRun("long"))
    }

    /// Measures of the command asked about before count for nothing for the next: its box fitted, or all of it seen, is
    /// not this one's.
    @Test func anotherCommandStartsOver() {
        var review = CommandReview()
        review.measured(command: 40, of: "short")
        review.measured(box: 40, of: "short")
        #expect(review.canRun("short"))
        #expect(!review.canRun("long"))
        review.measured(command: 900, of: "long")
        #expect(!review.canRun("long"))
        review.measured(box: 160, of: "long")
        #expect(!review.canRun("long"))

        // As tall, in as tall a box: nothing but the command itself tells the two apart.
        var scrolled = long("first")
        scroll(&scrolled, to: 0, 150, 300, 450, 600, 740, of: "first")
        #expect(scrolled.canRun("first"))
        #expect(!scrolled.canRun("second"))
        scrolled.measured(command: 900, of: "second")
        scrolled.measured(box: 160, of: "second")
        #expect(!scrolled.canRun("second"))
    }
}

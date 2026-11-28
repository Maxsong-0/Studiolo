// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Testing

/// Run waits until all of a script's command has been in view (security review, 2026-11-28; review F4): an agent can put
/// what matters lines below the first, out of the box.
struct CommandReviewTests {
    @Test func aCommandThatFitsCanRunAtOnce() {
        var review = CommandReview()
        review.measured(command: 40, of: "npm test")
        review.measured(box: 40, of: "npm test")
        #expect(review.canRun("npm test"))
    }

    @Test func aLongerOneWaitsForItsEnd() {
        var review = CommandReview()
        review.measured(command: 900, of: "long")
        review.measured(box: 160, of: "long")
        #expect(!review.canRun("long"))
        // Scrolled partway, or to two points short of the end: not yet.
        review.scrolled(offset: 300, visible: 160, content: 900, of: "long")
        #expect(!review.canRun("long"))
        review.scrolled(offset: 738, visible: 160, content: 900, of: "long")
        #expect(!review.canRun("long"))
        // To its end (within a point): now.
        review.scrolled(offset: 739.5, visible: 160, content: 900, of: "long")
        #expect(review.canRun("long"))
    }

    @Test func aPointOverTheBoxDoesNotFit() {
        var review = CommandReview()
        review.measured(command: 161, of: "long")
        review.measured(box: 160, of: "long")
        #expect(!review.canRun("long"))
        review.measured(command: 160.5, of: "long")
        #expect(review.canRun("long"))
    }

    /// Before the layout is done, a size of nothing is no answer: a box not measured yet, or one reported at nothing, is
    /// not one the command fits in, and a scroll of nothing is not its end.
    @Test func nothingMeasuredIsNotSeen() {
        #expect(!CommandReview().canRun("x"))
        var review = CommandReview()
        review.measured(command: 40, of: "x")
        #expect(!review.canRun("x"))
        review.measured(box: 0, of: "x")
        #expect(!review.canRun("x"))
        var boxOnly = CommandReview()
        boxOnly.measured(box: 160, of: "x")
        #expect(!boxOnly.canRun("x"))
        var scrolled = CommandReview()
        scrolled.measured(command: 900, of: "x")
        scrolled.measured(box: 160, of: "x")
        scrolled.scrolled(offset: 0, visible: 0, content: 0, of: "x")
        scrolled.scrolled(offset: 0, visible: 160, content: 0, of: "x")
        scrolled.scrolled(offset: 900, visible: 0, content: 900, of: "x")
        #expect(!scrolled.canRun("x"))
        // A report of nothing in the middle of a layout undoes no measure taken.
        var kept = CommandReview()
        kept.measured(command: 40, of: "x")
        kept.measured(box: 160, of: "x")
        kept.measured(box: 0, of: "x")
        kept.measured(command: 0, of: "x")
        #expect(kept.canRun("x"))
    }

    /// Sizes on the way to the final ones are no answer either (review R2-F6): all of a command in a box not yet held to
    /// its height is in view of no one.
    @Test func aLayoutOnItsWayIsNotItsEnd() {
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
    }

    /// The end seen is of the command as tall as it was: laid out taller since, it is to be scrolled to again.
    @Test func theEndIsOfTheCommandAsTallAsItIsNow() {
        var review = CommandReview()
        review.measured(command: 400, of: "long")
        review.measured(box: 160, of: "long")
        review.scrolled(offset: 240, visible: 160, content: 400, of: "long")
        #expect(review.canRun("long"))
        review.measured(command: 900, of: "long")
        #expect(!review.canRun("long"))
        review.scrolled(offset: 740, visible: 160, content: 900, of: "long")
        #expect(review.canRun("long"))
        // Scrolled back up, or a smaller size reported on the way: it has been seen all the same.
        review.scrolled(offset: 0, visible: 160, content: 900, of: "long")
        review.scrolled(offset: 140, visible: 160, content: 300, of: "long")
        #expect(review.canRun("long"))
        // Within a point, as scrolling to it is.
        review.measured(command: 901, of: "long")
        #expect(review.canRun("long"))
        review.measured(command: 901.5, of: "long")
        #expect(!review.canRun("long"))
    }

    /// Too tall to fit by less than there is to scroll: never a command that cannot be run at all.
    @Test func aFractionOverTheBoxIsSeenWhereItStands() {
        var review = CommandReview()
        review.measured(command: 160.8, of: "long")
        review.measured(box: 160, of: "long")
        #expect(!review.canRun("long"))
        review.scrolled(offset: 0, visible: 160, content: 160.8, of: "long")
        #expect(review.canRun("long"))
    }

    /// Measures of the command asked about before count for nothing for the next: its box fitted, or its end seen, is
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

        var scrolled = CommandReview()
        scrolled.measured(command: 900, of: "first")
        scrolled.measured(box: 160, of: "first")
        scrolled.scrolled(offset: 740, visible: 160, content: 900, of: "first")
        #expect(scrolled.canRun("first"))
        scrolled.measured(command: 900, of: "second")
        scrolled.measured(box: 160, of: "second")
        #expect(!scrolled.canRun("second"))
    }
}

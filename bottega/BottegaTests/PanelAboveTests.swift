// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import AppKit
import SwiftUI
import Testing

/// The scripts panel stands above the drawer, and its Run stays in the window however long the command is (T-252: it
/// hung down over the drawer's buttons, and a long command's Run was past the window's end).
@MainActor
struct PanelAboveTests {
    private struct Drawn {
        /// Down from the window's top: the panel's head, its foot, and the trailing end of both.
        let head: CGFloat
        let foot: CGFloat
        let trailing: CGFloat
    }

    /// A window 400 wide, a drawer 200 tall at its bottom, and above it a panel: 20 of head, a scrolled `content`, 20 of foot.
    private func drawn(window height: CGFloat, content: CGFloat) -> Drawn {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: height), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let head = NSView()
        let foot = NSView()
        let hosting = NSHostingView(rootView: Sample(head: head, foot: foot, room: Double(height) - 200, content: content))
        window.contentView = hosting
        for _ in 0..<2 {
            hosting.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        let headIn = head.convert(head.bounds, to: nil)
        let footIn = foot.convert(foot.bounds, to: nil)
        return Drawn(head: height - headIn.maxY, foot: height - footIn.minY, trailing: footIn.maxX)
    }

    @Test func standsOnTheTop() {
        let at = drawn(window: 600, content: 30)
        // The drawer starts at 400; as tall as what it holds: 20, 30 and 20.
        #expect(at.foot == 394)
        #expect(at.head == 394 - 70)
        #expect(at.trailing == 392)
    }

    @Test func longContentIsHeldToItsMost() {
        let at = drawn(window: 600, content: 900)
        #expect(at.foot == 394)
        #expect(at.head == 394 - 200)
    }

    /// Room for 120: the scrolled part gives way, not the head or the foot.
    @Test func shortRoomTakesFromTheScrolledPart() {
        let at = drawn(window: 320, content: 900)
        #expect(at.foot == 114)
        #expect(at.head == 6)
    }

    /// Where not even the least of it fits, the foot still stands on the drawer: what Run is in.
    @Test func noRoomKeepsTheFoot() {
        let at = drawn(window: 260, content: 900)
        #expect(at.foot == 54)
        #expect(at.head == 54 - 84)
    }

    @Test func hugs() {
        #expect(HugsUpTo.height(of: 30, most: 160, room: nil) == 30)
        #expect(HugsUpTo.height(of: 900, most: 160, room: nil) == 160)
        #expect(HugsUpTo.height(of: 900, most: 160, room: .infinity) == 160)
        #expect(HugsUpTo.height(of: 900, most: 160, room: 100) == 100)
        #expect(HugsUpTo.height(of: 900, most: 160, room: 0) == 44)
        #expect(HugsUpTo.height(of: 30, most: 160, room: 0) == 30)
        #expect(HugsUpTo.height(of: 30, most: 160, room: 100) == 30)
    }
}

private struct Sample: View {
    let head: NSView
    let foot: NSView
    let room: Double
    let content: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
            Color.gray.frame(height: 200)
                .panelAbove(room: room) {
                    if content > 0 {
                        VStack(spacing: 0) {
                            Marker(view: head).frame(height: 20)
                            HugsUpTo(most: 160) { ScrollView { Color.clear.frame(height: content) } }
                            Marker(view: foot).frame(height: 20)
                        }
                        .frame(width: 340)
                    }
                }
        }
    }
}

private struct Marker: NSViewRepresentable {
    let view: NSView
    func makeNSView(context: Context) -> NSView { view }
    func updateNSView(_ view: NSView, context: Context) {}
}

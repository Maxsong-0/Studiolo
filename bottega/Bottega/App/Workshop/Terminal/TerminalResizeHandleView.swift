// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import AppKit

/// The drawer's resize grip: a thin strip along its top edge with an up/down cursor and a
/// faint centred bar that grows on hover. AppKit rather than a SwiftUI gesture, because only a
/// cursor rect can tell the pointer what the strip does before it is pressed.
final class TerminalResizeHandleView: NSView {
    var onBegin: (() -> Void)?
    var onChange: ((CGFloat) -> Void)?
    var onEnd: (() -> Void)?

    private enum Grip {
        static let height: CGFloat = 2.5
        static let restWidth: CGFloat = 12
        static let shownWidth: CGFloat = 28
        static let alpha: Float = 0.6
        static let duration: CFTimeInterval = 0.18
    }

    private let gripLayer = CALayer()
    private var trackingArea: NSTrackingArea?
    private var pressOriginY: CGFloat = 0
    private var isHovering = false
    private var isDragging = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        gripLayer.cornerRadius = Grip.height / 2
        gripLayer.opacity = 0
        applyColors()
        layer?.addSublayer(gripLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            gripLayer.backgroundColor = NSColor.labelColor.cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    override func layout() {
        super.layout()
        updateGrip(animated: false)
    }

    private var showsGrip: Bool { isHovering || isDragging }

    private func updateGrip(animated: Bool) {
        let width = showsGrip ? Grip.shownWidth : Grip.restWidth
        CATransaction.begin()
        if animated {
            CATransaction.setAnimationDuration(Grip.duration)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        } else {
            CATransaction.setDisableActions(true)
        }
        gripLayer.frame = CGRect(
            x: (bounds.width - width) / 2,
            y: (bounds.height - Grip.height) / 2,
            width: width,
            height: Grip.height
        )
        gripLayer.opacity = showsGrip ? Grip.alpha : 0
        CATransaction.commit()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool { false }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .resizeUpDown)
    }

    override func mouseDown(with event: NSEvent) {
        pressOriginY = event.locationInWindow.y
        isDragging = true
        updateGrip(animated: true)
        onBegin?()
    }

    override func mouseDragged(with event: NSEvent) {
        onChange?(event.locationInWindow.y - pressOriginY)
    }

    override func mouseUp(with event: NSEvent) {
        onChange?(event.locationInWindow.y - pressOriginY)
        isDragging = false
        updateGrip(animated: true)
        onEnd?()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovering = true
        updateGrip(animated: true)
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        updateGrip(animated: true)
    }
}

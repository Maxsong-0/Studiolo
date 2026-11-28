// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import AppKit
import SwiftTerm

/// Stands between a line's terminal view and SwiftTerm's own handling of what the shell prints (T-252, review F12).
/// What a terminal shows can be any file an agent wrote (`cat`, `git log`, `git diff`), so the output gets no say over
/// the Mac: asking for the clipboard, to write it (OSC 52) or to have it read back into the shell, gets nothing; a link
/// opens only on the web (`TerminalRules.linkToOpen`). Everything else is passed on as SwiftTerm would have it.
///
/// In `Shared/` rather than with the terminal, so the tests run it on real SwiftTerm parsing.
final class TerminalGuard: TerminalViewDelegate {
    /// SwiftTerm's own handling: the terminal view itself, which keeps this guard (`LineTerminal`).
    private weak var next: (any TerminalViewDelegate)?
    private let openLink: @MainActor @Sendable (URL) -> Void

    init(
        passingOnTo next: any TerminalViewDelegate,
        openLink: @escaping @MainActor @Sendable (URL) -> Void = { _ = NSWorkspace.shared.open($0) }
    ) {
        self.next = next
        self.openLink = openLink
    }

    /// A terminal view that starts the line's shell, with its guard in place of the view itself, which is what SwiftTerm
    /// sets (`LocalProcessTerminalView.setup`). The view holds the guard weakly: whoever keeps the one keeps the other.
    @MainActor static func makeView(frame: NSRect) -> (view: LocalProcessTerminalView, outputGuard: TerminalGuard) {
        let view = LocalProcessTerminalView(frame: frame)
        let outputGuard = TerminalGuard(passingOnTo: view)
        view.terminalDelegate = outputGuard
        return (view, outputGuard)
    }

    // MARK: Kept from the output

    func clipboardCopy(source: TerminalView, content: Data) {}

    func clipboardRead(source: TerminalView) -> Data? { nil }

    /// From a click on the link, so on the main thread.
    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        guard let url = TerminalRules.linkToOpen(link) else { return }
        let openLink = self.openLink
        MainActor.assumeIsolated { openLink(url) }
    }

    // MARK: Passed on

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        next?.sizeChanged(source: source, newCols: newCols, newRows: newRows)
    }

    func setTerminalTitle(source: TerminalView, title: String) {
        next?.setTerminalTitle(source: source, title: title)
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        next?.hostCurrentDirectoryUpdate(source: source, directory: directory)
    }

    /// What the user types, on its way to the shell.
    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        next?.send(source: source, data: data)
    }

    func scrolled(source: TerminalView, position: Double) {
        next?.scrolled(source: source, position: position)
    }

    func bell(source: TerminalView) {
        next?.bell(source: source)
    }

    func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {
        next?.iTermContent(source: source, content: content)
    }

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
        next?.rangeChanged(source: source, startY: startY, endY: endY)
    }
}

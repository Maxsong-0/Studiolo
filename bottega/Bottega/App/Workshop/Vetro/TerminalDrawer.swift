// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import AppKit
import BottegaKit
import SwiftUI

/// The line's terminal, across the bottom of the main pane (the canvas's `termw`): what it is and where, its tabs, the
/// warning the design asks for, and the shell. Frosted glass, never a black box (ADR-047, 24).
struct TerminalDrawer: View {
    @Environment(WorkshopModel.self) private var model
    @Environment(Look.self) private var look
    let line: String
    /// Where new tabs open; nil when none can now (a card back in the queue, say), with `why`. What the line still has
    /// running is here either way.
    let place: Workplace?
    let why: String?
    /// The main pane's height, which the drawer leaves the page its share of.
    let pane: Double

    @State private var dragOrigin: Double?
    /// While the top edge is dragged; kept on release, so a drag writes the setting once.
    @State private var dragHeight: Double?
    @State private var showsScripts = Self.startsWithScripts

    private static let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    private static var startsWithScripts: Bool {
        #if DEBUG
        ScriptsForAScreenshot.asked != nil
        #else
        false
        #endif
    }

    var body: some View {
        let terminals = model.terminals
        let tabs = terminals.tabs(of: line)
        let selected = terminals.selected(in: line)
        VStack(alignment: .leading, spacing: 0) {
            header(tabs: tabs, selected: selected)
            Text("An agent wrote in this directory. Tools that read its files on their own, like direnv and mise, will read what it wrote.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .padding(.horizontal, 22)
                .padding(.bottom, 5)
            Group {
                if let selected {
                    shell(selected)
                } else {
                    noShell
                }
            }
            .padding(EdgeInsets(top: 0, leading: 22, bottom: 12, trailing: 8))
        }
        .frame(height: TerminalRules.height(dragHeight ?? terminals.height, pane: pane))
        .frame(maxWidth: .infinity)
        .background(look.terminalFrost, in: Self.shape)
        .overlay {
            Self.shape.strokeBorder(look.line, lineWidth: 1)
            Self.shape.inset(by: 0.5).stroke(
                LinearGradient(colors: [look.rim, .clear], startPoint: .top, endPoint: .center), lineWidth: 1)
        }
        .overlay(alignment: .top) { edge }
        .overlay(alignment: .topTrailing) {
            if showsScripts, let place {
                ScriptsPanel(line: line, place: place) { showsScripts = false }
                    // Above the drawer, its bottom just over the drawer's top.
                    .alignmentGuide(VerticalAlignment.top) { $0[.bottom] + 6 }
                    .padding(.trailing, 8)
                    .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .bottomTrailing)))
            }
        }
        .animation(.easeOut(duration: 0.16), value: showsScripts)
        .padding(EdgeInsets(top: 0, leading: 10, bottom: TerminalRules.gapBelow, trailing: 10))
        .onChange(of: line) { showsScripts = false }
        // Its list, and the command it may be asking about, are of the worktree it opened on (review R2-F7).
        .onChange(of: place) { showsScripts = false }
    }

    // MARK: Header

    private func header(tabs: [LineTerminal], selected: LineTerminal?) -> some View {
        // Where the shell in front runs, which is where typing goes; the line may work in another worktree by now.
        let shown = selected.map { Workplace(worktree: $0.worktree, gitDir: $0.gitDir) } ?? place
        return HStack(spacing: 6) {
            Text(verbatim: "Terminal · \(UntrustedText.line(shown?.name ?? "", limit: 48)) · this Mac only")
                .font(.system(size: 10, design: .monospaced))
                .textCase(.uppercase)
                .tracking(0.5)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(Text(verbatim: UntrustedText.line(shown?.worktree ?? "", limit: 400)))
            // One plain shell needs no tab of its own; a second, or a script's, does.
            if tabs.count > 1 || tabs.contains(where: { $0.script != nil }) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 3) {
                        ForEach(tabs) { tab in
                            TerminalTab(
                                tab: tab, isSelected: tab.id == selected?.id,
                                noRestart: tab.hasEnded ? model.noRestart(of: tab) : nil,
                                select: { model.terminals.select(tab) },
                                restart: { model.restartTerminal(tab) },
                                close: { close(tab) })
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            tool("play", help: why ?? "Run a script from the line's worktree", label: "Scripts", isOn: showsScripts, isEnabled: place != nil) {
                if place != nil { showsScripts.toggle() }
            }
            tool("plus", help: why ?? "New terminal", label: "New terminal", isEnabled: place != nil) {
                model.newTerminal(in: line)
            }
            tool("chevron.down", help: "Hide the terminal (⌘J)", label: "Hide terminal") { model.terminals.hide(line) }
        }
        .padding(EdgeInsets(top: 0, leading: 22, bottom: 0, trailing: 8))
        .frame(height: 34)
    }

    private func tool(
        _ symbol: String, help: String, label: String, isOn: Bool = false, isEnabled: Bool = true, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 28, height: 28)
                .background(isOn ? look.selection : .clear, in: .rect(cornerRadius: 8))
                .contentShape(.rect(cornerRadius: 8))
                // Dimmed rather than disabled, as the header's own button: the help says why.
                .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(help)
        .accessibilityLabel(label)
        .accessibilityHint(isEnabled ? "" : help)
    }

    // MARK: Body

    private func shell(_ tab: LineTerminal) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            LineTerminalHost(
                terminal: tab, colors: look.terminalColors, wantsFocus: model.terminals.wantsFocus == tab.id,
                tookFocus: { model.terminals.wantsFocus = nil },
                onEscapeAtPrompt: { model.terminals.hide(line) }
            )
            .id(tab.id)
            if tab.hasEnded {
                HStack(spacing: 10) {
                    Text(verbatim: ended(tab)).foregroundStyle(.secondary)
                    restartButton(tab)
                }
                .font(.system(size: 11.5))
            }
        }
    }

    private func restartButton(_ tab: LineTerminal) -> some View {
        let noRestart = model.noRestart(of: tab)
        return Button("Start a New Shell") { model.restartTerminal(tab) }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
            .opacity(noRestart == nil ? 1 : 0.4)
            .help(noRestart ?? "Start a new shell in this tab")
            .accessibilityHint(noRestart ?? "")
    }

    private func ended(_ tab: LineTerminal) -> String {
        if case .failed(let why) = tab.phase { return why }
        return "The shell has exited."
    }

    private var noShell: some View {
        VStack(spacing: 8) {
            Text("No shell open for this line").font(.system(size: 12)).foregroundStyle(.secondary)
            Button("New Shell") { model.newTerminal(in: line) }
                .buttonStyle(.glass)
                .controlSize(.small)
                .disabled(place == nil)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Asked first while a command runs in it.
    private func close(_ tab: LineTerminal) {
        if tab.isBusy, !TerminalAsk.confirm(TerminalRules.closeQuestion, doing: "Close") { return }
        model.closeTerminal(tab)
    }

    // MARK: The top edge

    private var edge: some View {
        TerminalEdge(
            onBegin: { dragOrigin = TerminalRules.height(model.terminals.height, pane: pane) },
            onChange: { delta in
                let origin = dragOrigin ?? model.terminals.height
                dragHeight = TerminalRules.height(origin + Double(delta), pane: pane)
            },
            onEnd: {
                if let dragHeight { model.terminals.height = dragHeight }
                dragHeight = nil
                dragOrigin = nil
            }
        )
        .frame(height: 8)
    }
}

/// A shell's tab. Plain, not AppKit's own control: nothing on it is signed, but it keeps to how the window's other
/// small controls are drawn.
private struct TerminalTab: View {
    @Environment(Look.self) private var look
    let tab: LineTerminal
    let isSelected: Bool
    /// Why its exited shell gets no other in its place; nil, it does.
    let noRestart: String?
    let select: () -> Void
    let restart: () -> Void
    let close: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: tab.script == nil ? "terminal" : "play").font(.system(size: 9.5, weight: .semibold))
            Text(verbatim: UntrustedText.line(tab.title, limit: 32)).lineLimit(1)
            // An exited shell is one click from another, here as in the drawer below.
            if tab.hasEnded {
                Button(action: restart) {
                    Image(systemName: "arrow.clockwise").font(.system(size: 8.5, weight: .bold))
                }
                .buttonStyle(.plain)
                .opacity(noRestart == nil ? 1 : 0.4)
                .help(noRestart ?? "Start a new shell in this tab")
                .accessibilityLabel(Text(verbatim: "Restart \(UntrustedText.line(tab.title, limit: 32))"))
                .accessibilityHint(noRestart ?? "")
            }
            Button(action: close) {
                Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold))
            }
            .buttonStyle(.plain)
            .opacity(isHovering || isSelected ? 1 : 0)
            // Hidden is not there to be pressed: the tab selects where its cross would be.
            .allowsHitTesting(isHovering || isSelected)
            .help("Close this tab")
            .accessibilityLabel(Text(verbatim: "Close \(UntrustedText.line(tab.title, limit: 32))"))
        }
        .font(.system(size: 11.5))
        .padding(.horizontal, 9)
        .frame(height: 24)
        .foregroundStyle(isSelected ? .primary : .secondary)
        .background(isSelected ? look.selection : .clear, in: .capsule)
        .contentShape(.capsule)
        .onTapGesture(perform: select)
        .onHover { isHovering = $0 }
        .opacity(tab.hasEnded ? 0.6 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Asks before something that would end a running command. AppKit's alert: nothing on it is signed.
@MainActor
enum TerminalAsk {
    static func confirm(_ question: String, doing action: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = question
        alert.addButton(withTitle: action)
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }
}

/// The drawer's top edge, which drags its height (`TerminalResizeHandleView`, with the cursor that says so).
private struct TerminalEdge: NSViewRepresentable {
    let onBegin: () -> Void
    /// How far the pointer has gone since the press, upward positive, the way the drawer grows.
    let onChange: (CGFloat) -> Void
    let onEnd: () -> Void

    func makeNSView(context: Context) -> TerminalResizeHandleView {
        let view = TerminalResizeHandleView()
        apply(to: view)
        return view
    }

    func updateNSView(_ view: TerminalResizeHandleView, context: Context) { apply(to: view) }

    private func apply(to view: TerminalResizeHandleView) {
        view.onBegin = onBegin
        view.onChange = onChange
        view.onEnd = onEnd
    }
}

/// Holds a line's terminal view, which lives as long as its tab does, and moves it into whichever drawer shows it.
/// The container coalesces SwiftTerm's re-wrapping while the window is resized (`TerminalHostContainer`).
struct LineTerminalHost: NSViewRepresentable {
    let terminal: LineTerminal
    let colors: TerminalColors
    let wantsFocus: Bool
    let tookFocus: () -> Void
    /// Escape with the shell at its prompt puts the drawer away, as ⌘J does; a program in front (vim, less, an agent's
    /// CLI) gets its Escape as ever.
    let onEscapeAtPrompt: () -> Void

    final class Coordinator {
        var keyMonitor: Any?

        deinit {
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> TerminalHostContainer {
        let container = TerminalHostContainer()
        attach(to: container)
        let view = terminal.view
        let onEscapeAtPrompt = onEscapeAtPrompt
        context.coordinator.keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak view] event in
            guard let view, event.keyCode == 53,  // Escape
                  event.modifierFlags.intersection(KeyChord.allowedModifiers).isEmpty,
                  event.window?.firstResponder === view,
                  TerminalSession.foregroundJobIsTheShell(view.process.shellPid)
            else { return event }
            onEscapeAtPrompt()
            return nil
        }
        return container
    }

    func updateNSView(_ container: TerminalHostContainer, context: Context) {
        terminal.apply(colors)
        if terminal.view.superview !== container { attach(to: container) }
        container.hostedView = terminal.view
        // A terminal just opened takes the keyboard once it is in its window; not during the update, which must not
        // change what it reads.
        guard wantsFocus else { return }
        let view = terminal.view
        let tookFocus = tookFocus
        Task { @MainActor in
            guard let window = view.window else { return }
            tookFocus()
            window.makeFirstResponder(view)
        }
    }

    private func attach(to container: TerminalHostContainer) {
        let view = terminal.view
        view.removeFromSuperview()
        view.frame = container.bounds
        view.autoresizingMask = [.width, .height]
        container.addSubview(view)
        terminal.apply(colors)
        container.hostedView = view
    }
}

// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import AppKit
import BottegaKit
import SwiftUI

/// The scripts the worktree's own `bottega.json` (or `droppy-code.json`) lists, over the drawer (vault Bottega-6 D7).
/// The agent can write that file, so a command runs only after the user has seen it as it is and pressed Run, once
/// per command and worktree while the app is open (`ScriptStep`). In the window rather than a popover or a menu: a
/// press there is the event being handled, which `HumanInput` takes; a menu's pick with the mouse is not.
struct ScriptsPanel: View {
    @Environment(WorkshopModel.self) private var model
    @Environment(Look.self) private var look
    let line: String
    let place: Workplace
    let close: () -> Void

    @State private var reading: WorktreeScripts.Reading?
    /// The script whose command is up for the user to say yes to, and the worktree whose file it is from.
    @State private var asking: Asked?
    @State private var problem: String?
    @State private var hovered: String?
    /// Run waits until all of the command has been in view (`CommandReview`).
    @State private var review = CommandReview()

    private struct Asked {
        let script: WorktreeScript
        let place: Workplace
    }

    private static let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let asking { confirmation(asking) } else { list }
            if let problem {
                Text(verbatim: problem).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(width: 340, alignment: .leading)
        .glassBehind(.regular, in: Self.shape)
        .vetroEdge(in: Self.shape)
        // A click on it stays on it.
        .contentShape(.rect)
        .onTapGesture {}
        .onAppear {
            reading = WorktreeScripts.read(in: place.worktree)
            #if DEBUG
            if let name = ScriptsForAScreenshot.asked, case .listed(_, let scripts)? = reading {
                asking = scripts.first { $0.name == name }.map { Asked(script: $0, place: place) }
            }
            #endif
        }
    }

    // MARK: The list

    @ViewBuilder private var list: some View {
        HStack {
            Text("Scripts").font(.system(size: 13, weight: .semibold))
            Spacer()
            if case .listed(let file, _)? = reading {
                Text(verbatim: file).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
            }
        }
        switch reading {
        case nil:
            EmptyView()
        case .noFile?:
            note("This worktree has no bottega.json or droppy-code.json at its root.")
        case .unreadable(let file, let why)?:
            note(Self.unreadable(file, why))
        case .listed(let file, let scripts)? where scripts.isEmpty:
            note("\(file) lists no scripts.")
        case .listed(_, let scripts)?:
            ScrollView {
                VStack(alignment: .leading, spacing: 2) { ForEach(scripts) { row($0) } }
            }
            .frame(maxHeight: 260)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text).font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private func row(_ script: WorktreeScript) -> some View {
        // Plain: AppKit's own buttons follow the mouse themselves, and the press is no longer the event being handled
        // when they act (T-243).
        Button { press(script) } label: {
            HStack(spacing: 9) {
                Image(systemName: Self.symbol(for: script.icon)).font(.system(size: 12)).frame(width: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: UntrustedText.line(script.name, limit: 60)).font(.system(size: 12.5))
                    Text(verbatim: UntrustedText.line(script.command, limit: 90))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(hovered == script.id ? look.hover : .clear, in: .rect(cornerRadius: 8))
            .contentShape(.rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 ? script.id : (hovered == script.id ? nil : hovered) }
        .help(Text(verbatim: UntrustedText.line(script.command, limit: 400)))
    }

    // MARK: Saying yes

    private func confirmation(_ asked: Asked) -> some View {
        let script = asked.script
        let revealed = UntrustedText.revealing(script.command)
        let folder = UntrustedText.line(asked.place.name, limit: 48)
        return VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: "Run “\(UntrustedText.line(script.name, limit: 60))”?").font(.system(size: 13, weight: .semibold))
            Text(verbatim: "An agent can change this file. This is the command as it stands, run as you in \(folder), the line's worktree.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            // An agent can put what matters lines below the first, out of the box: how long the command is stands next
            // to it, the scroll bar stays, and Run waits until all of it has been in view (security review, 2026-11-28).
            ScrollView {
                Text(verbatim: revealed.text)
                    .font(.system(size: 11.5, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .onGeometryChange(for: Double.self) { Double($0.size.height) } action: {
                        review.measured(command: $0, of: script.command)
                    }
            }
            .scrollIndicators(.visible)
            .frame(maxHeight: 160)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: Double.self) { Double($0.size.height) } action: { review.measured(box: $0, of: script.command) }
            .onScrollGeometryChange(for: [Double].self) { geometry in
                [Double(geometry.contentOffset.y), Double(geometry.containerSize.height), Double(geometry.contentSize.height)]
            } action: { _, scroll in
                review.scrolled(offset: scroll[0], visible: scroll[1], content: scroll[2], of: script.command)
            }
            .background(look.surface, in: .rect(cornerRadius: 8, style: .continuous))
            .vetroEdge(in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(verbatim: WorktreeScripts.size(of: script.command) + (review.canRun(script.command) ? "" : " · scroll through all of it to run it"))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            if revealed.hidden > 0 {
                Text(verbatim: Self.hidden(revealed.hidden))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") {
                    asking = nil
                    problem = nil
                }
                .buttonStyle(.glass)
                // No Return for it: Return typed into the terminal below must stay the terminal's.
                Button("Run") { run(asked) }
                    .buttonStyle(.glassProminent)
                    .disabled(!review.canRun(script.command))
            }
        }
    }

    static func hidden(_ count: Int) -> String {
        count == 1
            ? "One character in it shows nothing; it is written out above as ⟨U+…⟩."
            : "\(count) characters in it show nothing; they are written out above as ⟨U+…⟩."
    }

    // MARK: Acting

    /// Where the line works as of the press decides, not where it did when the list was drawn.
    private func press(_ script: WorktreeScript) {
        let isHuman = (try? HumanInput.take()) != nil
        guard let now = model.terminalPlace(of: line) else { return take(.moved, at: place) }
        take(model.terminals.press(script.name, in: line, at: now, isHuman: isHuman), at: now)
    }

    private func run(_ asked: Asked) {
        let isHuman = (try? HumanInput.take()) != nil
        let now = model.terminalPlace(of: line)
        take(model.terminals.confirm(asked.script, seenIn: asked.place, in: line, at: now, isHuman: isHuman), at: now ?? place)
    }

    private func take(_ outcome: ScriptStep.Outcome, at place: Workplace) {
        switch outcome {
        case .confirm(let script):
            asking = Asked(script: script, place: place)
            problem = nil
        case .start:
            asking = nil
            problem = nil
            close()
        case .refused:
            problem = "That press did not come from your keyboard or mouse. Click Run yourself."
        case .moved:
            asking = nil
            problem = "The line does not work in that worktree any more. Nothing was run."
        case .gone:
            asking = nil
            reading = WorktreeScripts.read(in: place.worktree)
            problem = "The file no longer lists that script."
        case .unreadable(let file, let why):
            asking = nil
            reading = .unreadable(file: file, why)
            problem = nil
        }
    }

    static func unreadable(_ file: String, _ why: WorktreeScripts.Problem) -> String {
        switch why {
        case .notAPlainFile: "\(file) is not a plain file (a link, or a folder), so it is not read."
        case .cannotOpen: "\(file) could not be opened (its permissions, say), so it is not read."
        case .tooBig: "\(file) is larger than 256 KB, so it is not read."
        case .notScripts: "\(file) is not a list of scripts: it should be JSON with a \"scripts\" list."
        }
    }

    /// The five words the upstream app knew keep their marks; anything else is taken as an SF Symbol's name, and one
    /// this Mac has no symbol for gets the plain mark.
    static func symbol(for icon: String?) -> String {
        switch icon {
        case "test": "checkmark.seal"
        case "lint": "wand.and.stars"
        case "configure": "gearshape"
        case "build": "hammer"
        case "debug": "ant"
        case let name? where NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil: name
        default: "play"
        }
    }
}

#if DEBUG
/// `BOTTEGA_SCRIPTS=<name>`: the drawer's scripts panel is up, asking about that script, for a screenshot. Nothing runs:
/// Run still takes a press.
enum ScriptsForAScreenshot {
    static let asked = ProcessInfo.processInfo.environment["BOTTEGA_SCRIPTS"]
}
#endif

// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import AppKit
import SwiftTerm

/// One shell in a line's worktree (vault Bottega-6 D7, T-252): Bottega starts it itself, as the user, on this Mac;
/// nothing about it goes through LMAS. What it is started with is `TerminalEnvironment`'s.
@MainActor @Observable
final class LineTerminal: Identifiable {
    enum Phase: Equatable {
        /// Reading the login shell's environment and the repository's object format, before the shell starts.
        case starting
        case running
        /// The shell has exited; the drawer offers another in its place.
        case ended
        case failed(String)
    }

    let id = UUID()
    let line: String
    let worktree: String
    let gitDir: String
    let title: String
    /// The script the tab was opened to run: running it again starts it over in this tab.
    let script: String?
    private(set) var phase: Phase = .starting

    @ObservationIgnored let view: LocalProcessTerminalView
    @ObservationIgnored private var bridge: Bridge?
    /// Between the view and what the shell prints: no clipboard for it, links only to the web (`TerminalGuard`). The
    /// view holds it weakly.
    @ObservationIgnored private let outputGuard: TerminalGuard
    @ObservationIgnored private var applied: TerminalColors?

    init(line: String, worktree: String, gitDir: String, title: String, script: String?, command: String?) {
        self.line = line
        self.worktree = worktree
        self.gitDir = gitDir
        self.title = title
        self.script = script
        let (view, outputGuard) = TerminalGuard.makeView(frame: NSRect(x: 0, y: 0, width: 640, height: 200))
        self.view = view
        self.outputGuard = outputGuard
        // SF Mono, as every bit of code in the window (Bottega-5).
        view.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        view.optionAsMetaKey = true
        let bridge = Bridge(terminal: self)
        self.bridge = bridge
        view.processDelegate = bridge
        Task { await start(command) }
    }

    /// As the rules see it.
    var tabPlace: TerminalRules.TabPlace { .init(script: script, worktree: worktree, gitDir: gitDir) }

    var hasEnded: Bool {
        switch phase {
        case .ended, .failed: true
        case .starting, .running: false
        }
    }

    /// A command is running in it, so ending it would end that too.
    var isBusy: Bool {
        TerminalRules.isBusy(
            isRunning: phase == .running, foregroundIsTheShell: Self.foregroundJobIsTheShell(view.process.shellPid))
    }

    /// Whether the shell owns the foreground of its terminal: true at the prompt, false while
    /// a job it started (vim, claude, less) has the terminal. Read from the kernel's view of
    /// the shell, since the pty's master side answers no `tcgetpgrp` to a process it is not
    /// the controlling terminal of.
    nonisolated static func foregroundJobIsTheShell(_ shell: pid_t) -> Bool {
        guard shell > 0 else { return false }
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, shell]
        guard sysctl(&name, 4, &info, &size, nil, 0) == 0, size > 0 else { return false }
        return info.kp_eproc.e_tpgid == info.kp_eproc.e_pgid
    }

    private func start(_ command: String?) async {
        // Launched from Finder, the app has a bare PATH; the shell gets the one the user's own login shell sets.
        await LoginEnvironment.load()
        let inherited = LoginEnvironment.current
        let objectFormat = await Self.objectFormat(worktree: worktree, gitDir: gitDir, inherited: inherited)
        // Closed, or its line archived, while this was being found out.
        guard phase == .starting else { return }
        let environment = TerminalEnvironment.make(
            inherited: inherited, worktree: worktree, gitDir: gitDir, objectFormat: objectFormat)
        let launch = TerminalLaunch.shell(LoginEnvironment.userShell(), in: worktree, running: command)
        view.startProcess(
            executable: launch.executable, args: launch.arguments,
            environment: environment.map { "\($0.key)=\($0.value)" },
            execName: launch.execName, currentDirectory: launch.directory)
        phase = view.process.running ? .running : .failed("The shell could not be started.")
    }

    /// sha1 or sha256, which the empty tree's name in `attr.tree` depends on. Asked of git in the git folder LMAS
    /// keeps; should git not answer, sha1, which nearly every repository is.
    private static func objectFormat(worktree: String, gitDir: String, inherited: [String: String]) async -> String {
        let environment = TerminalEnvironment.make(inherited: inherited, worktree: worktree, gitDir: gitDir)
        guard let git = LoginEnvironment.which("git", in: environment),
              let result = try? await Shell.run(
                git, ["rev-parse", "--show-object-format"], in: URL(fileURLWithPath: worktree), environment: environment,
                timeout: 5),
              result.succeeded
        else { return "sha1" }
        return result.trimmedOutput == "sha256" ? "sha256" : "sha1"
    }

    /// The shell and whatever it is running, gone: closing the terminal hangs up on them, as closing a window of
    /// Terminal does.
    func end() {
        if phase == .running { view.terminate() }
        if phase != .ended { phase = .ended }
    }

    fileprivate func shellExited() {
        if phase == .running { phase = .ended }
    }

    /// The glass's colours (`TerminalColors`). Its own background is clear: the drawer's frost is under it, the same
    /// under the tabs as under the text. Setting colours redraws the whole screen, so only on a change.
    func apply(_ colors: TerminalColors) {
        guard applied != colors else { return }
        applied = colors
        let ink = colors.foreground.nsColor
        view.nativeBackgroundColor = colors.frost.nsColor.withAlphaComponent(0)
        view.nativeForegroundColor = ink
        // The ink itself, thin: a highlight that reads on light glass and dark alike, and keeps to the glass's colours.
        view.selectedTextBackgroundColor = ink.withAlphaComponent(0.2)
        view.selectedTextForegroundColor = ink
        view.installColors(colors.ansi.map { SwiftTerm.Color(red8: UInt16($0.r), green8: UInt16($0.g), blue8: UInt16($0.b)) })
    }
}

extension TerminalRGB {
    var nsColor: NSColor {
        NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
    }
}

/// SwiftTerm's callbacks, which arrive on the main thread.
private final class Bridge: NSObject, LocalProcessTerminalViewDelegate {
    weak var terminal: LineTerminal?

    init(terminal: LineTerminal) {
        self.terminal = terminal
    }

    func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

    func setTerminalTitle(source: LocalProcessTerminalView, title: String) {}

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func processTerminated(source: TerminalView, exitCode: Int32?) {
        let terminal = self.terminal
        Task { @MainActor in terminal?.shellExited() }
    }
}

// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Foundation
import Synchronization

struct ShellResult: Sendable {
    var status: Int32
    var stdout: Data

    var succeeded: Bool { status == 0 }
    var output: String { String(decoding: stdout, as: UTF8.self) }
    var trimmedOutput: String { output.trimmingCharacters(in: .whitespacesAndNewlines) }
}

enum Shell {
    /// Runs a process to completion off the main actor and collects its output.
    @concurrent
    static func run(
        _ executable: URL,
        _ arguments: [String],
        in directory: URL? = nil,
        environment: [String: String]? = nil,
        timeout: TimeInterval = 120
    ) async throws -> ShellResult {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        if let directory { process.currentDirectoryURL = directory }
        process.environment = environment ?? LoginEnvironment.current

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        process.standardInput = FileHandle.nullDevice

        let collector = OutputCollector()
        stdout.fileHandleForReading.readabilityHandler = collector.reader(for: .stdout)
        stderr.fileHandleForReading.readabilityHandler = collector.reader(for: .stderr)

        let cancelled = Mutex(false)
        var deadline: Task<Void, Never>?
        defer {
            deadline?.cancel()
            stdout.fileHandleForReading.readabilityHandler = nil
            stderr.fileHandleForReading.readabilityHandler = nil
        }
        let status: Int32 = try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                let once = OnceContinuation(continuation)
                process.terminationHandler = { process in
                    once.resume(returning: process.terminationStatus)
                }
                do {
                    try cancelled.withLock { isCancelled in
                        if isCancelled { throw CancellationError() }
                        try process.run()
                    }
                    deadline = Task {
                        do { try await Task.sleep(for: .seconds(timeout)) }
                        catch { return }
                        terminate(process)
                    }
                } catch {
                    once.resume(throwing: error)
                }
            }
        } onCancel: {
            cancelled.withLock { isCancelled in
                isCancelled = true
                terminate(process)
            }
        }
        deadline?.cancel()
        try Task.checkCancellation()
        let output = await collector.finished(within: 3)
        try Task.checkCancellation()
        return ShellResult(status: status, stdout: output)
    }

    private static func terminate(_ process: Process) {
        guard process.isRunning else { return }
        process.terminate()
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1) {
            guard process.isRunning else { return }
            let pid = process.processIdentifier
            kill(getpgid(pid) == pid ? -pid : pid, SIGKILL)
        }
    }
}

/// Resumes a continuation exactly once, however many callbacks race to finish it.
final class OnceContinuation<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, Error>?

    init(_ continuation: CheckedContinuation<Value, Error>) {
        self.continuation = continuation
    }

    func resume(returning value: Value) {
        take()?.resume(returning: value)
    }

    func resume(throwing error: Error) {
        take()?.resume(throwing: error)
    }

    private func take() -> CheckedContinuation<Value, Error>? {
        lock.withLock {
            let continuation = self.continuation
            self.continuation = nil
            return continuation
        }
    }
}

/// Both streams are read to their end, so that neither fills up and stops the process; what it printed as errors is
/// not kept.
private final class OutputCollector: @unchecked Sendable {
    enum Stream: Hashable {
        case stdout
        case stderr
    }

    private let lock = NSLock()
    private var stdout = Data()
    private var closed: Set<Stream> = []
    private var waiters: [OnceContinuation<Void>] = []

    func reader(for stream: Stream) -> @Sendable (FileHandle) -> Void {
        { [self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                close(stream)
            } else if stream == .stdout {
                lock.withLock { stdout.append(data) }
            }
        }
    }

    func finished(within timeout: TimeInterval) async -> Data {
        if let output = lock.withLock({ closed.count == 2 ? stdout : nil }) { return output }
        let deadline = Task {
            do { try await Task.sleep(for: .seconds(timeout)) }
            catch { return }
            close(.stdout)
            close(.stderr)
        }
        defer { deadline.cancel() }
        await withTaskCancellationHandler {
            try? await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let once = OnceContinuation(continuation)
                let isDone = lock.withLock {
                    if closed.count == 2 { return true }
                    waiters.append(once)
                    return false
                }
                if isDone { once.resume(returning: ()) }
            }
        } onCancel: {
            close(.stdout)
            close(.stderr)
        }
        return lock.withLock { stdout }
    }

    private func close(_ stream: Stream) {
        let ready: [OnceContinuation<Void>] = lock.withLock {
            guard closed.insert(stream).inserted, closed.count == 2 else { return [] }
            let ready = waiters
            waiters.removeAll()
            return ready
        }
        for waiter in ready { waiter.resume(returning: ()) }
    }
}

/// The user's login shell environment. Apps launched from Finder inherit a
/// minimal PATH that lacks the user's own tools, so this is read once, for the first terminal.
enum LoginEnvironment {
    private static let cached = Mutex<[String: String]?>(nil)
    /// The one read of the login shell: whatever asks before it lands waits on the same task.
    private static let loading = Mutex<Task<Void, Never>?>(nil)

    private static let excludedKeys: Set<String> = [
        "_", "SHLVL", "PWD", "OLDPWD", "TERM", "TERM_PROGRAM", "TERM_PROGRAM_VERSION",
        "TERM_SESSION_ID", "COLORTERM", "ITERM_SESSION_ID", "XPC_SERVICE_NAME",
        "__CFBundleIdentifier", "CLAUDECODE", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_CODE_SSE_PORT",
    ]

    static var current: [String: String] {
        cached.withLock { $0 } ?? fallbackEnvironment
    }

    /// The process's own environment, for the moments before the login shell has answered:
    /// built once, since every reader in that window asked for a fresh copy.
    private static let fallbackEnvironment = fallback()

    static func load() async {
        let task = loading.withLock { current -> Task<Void, Never> in
            if let current { return current }
            let started = Task { await read() }
            current = started
            return started
        }
        await task.value
    }

    @concurrent
    private static func read() async {
        let marker = "__DROPPY_CODE_ENVIRONMENT__"
        let script = "printf '\(marker)'; /usr/bin/env -0; printf '\(marker)'"
        var environment = fallbackEnvironment
        let shell = URL(fileURLWithPath: userShell())
        if let result = try? await Shell.run(shell, ["-l", "-i", "-c", script], environment: environment, timeout: 8) {
            let text = result.output
            if let start = text.range(of: marker),
               let end = text.range(of: marker, options: .backwards),
               start.upperBound < end.lowerBound {
                for entry in text[start.upperBound..<end.lowerBound].split(separator: "\0") {
                    guard let equals = entry.firstIndex(of: "=") else { continue }
                    let key = String(entry[..<equals])
                    guard !key.isEmpty, !excludedKeys.contains(key) else { continue }
                    environment[key] = String(entry[entry.index(after: equals)...])
                }
            }
        }
        environment["PATH"] = augmentedPath(environment["PATH"])
        let resolved = environment
        cached.withLock { $0 = resolved }
    }

    static func which(_ name: String, in environment: [String: String]) -> URL? {
        let fileManager = FileManager.default
        if name.contains("/") {
            let path = (name as NSString).expandingTildeInPath
            return fileManager.isExecutableFile(atPath: path) ? URL(fileURLWithPath: path) : nil
        }
        let path = environment["PATH"] ?? augmentedPath(nil)
        for directory in path.split(separator: ":") {
            let candidate = URL(fileURLWithPath: String(directory)).appendingPathComponent(name)
            if fileManager.isExecutableFile(atPath: candidate.path) { return candidate }
        }
        return nil
    }

    static func userShell() -> String {
        let fileManager = FileManager.default
        if let shell = ProcessInfo.processInfo.environment["SHELL"], fileManager.isExecutableFile(atPath: shell) {
            return shell
        }
        if let entry = getpwuid(getuid()), let shell = entry.pointee.pw_shell {
            let path = String(cString: shell)
            if fileManager.isExecutableFile(atPath: path) { return path }
        }
        return "/bin/zsh"
    }

    private static func augmentedPath(_ path: String?) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var entries = (path ?? "").split(separator: ":").map(String.init)
        let common = [
            "/opt/homebrew/bin", "/opt/homebrew/sbin", "/usr/local/bin", "\(home)/.local/bin",
            "\(home)/.bun/bin", "\(home)/.cargo/bin", "\(home)/.npm-global/bin", "\(home)/.volta/bin",
            "/usr/bin", "/bin", "/usr/sbin", "/sbin",
        ]
        for directory in common where !entries.contains(directory) {
            entries.append(directory)
        }
        return entries.joined(separator: ":")
    }

    private static func fallback() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        for key in excludedKeys { environment.removeValue(forKey: key) }
        environment["PATH"] = augmentedPath(environment["PATH"])
        if environment["LANG"] == nil { environment["LANG"] = "en_US.UTF-8" }
        return environment
    }
}

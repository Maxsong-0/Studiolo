// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Foundation
import Testing

/// The environment a line's terminal runs in (vault Bottega-6 D7, Bottega-8 A3). The worktree is the agent's: what
/// it wrote there must not get git to run anything, and git must not wander off to a `.git` it planted. Each trap
/// below is shown to go off without the terminal's environment first, so a test that passes is not one whose trap
/// never worked.
struct TerminalEnvironmentTests {
    private let worktree = "/Users/max/wt/card-1"
    private let gitDir = "/Users/max/app/.git/worktrees/card-1"

    // MARK: What it sets

    @Test func gitIsPinnedToTheWorktreeAndItsOwnGitFolder() {
        let environment = TerminalEnvironment.make(inherited: [:], worktree: worktree, gitDir: gitDir)
        #expect(environment["GIT_DIR"] == gitDir)
        #expect(environment["GIT_WORK_TREE"] == worktree)
    }

    @Test func hooksFsmonitorSubmodulesAndTheWorktreesAttributesAreOffOverEveryConfigFile() {
        let environment = TerminalEnvironment.make(inherited: [:], worktree: worktree, gitDir: gitDir)
        let settings = TerminalEnvironment.gitSettings(objectFormat: "sha1")
        #expect(
            settings == [
                .init("core.hooksPath", "/dev/null"),
                .init("core.fsmonitor", "false"),
                .init("safe.bareRepository", "explicit"),
                .init("submodule.recurse", "false"),
                .init("diff.ignoreSubmodules", "all"),
                .init("fetch.recurseSubmodules", "false"),
                .init("push.recurseSubmodules", "no"),
                .init("attr.tree", "4b825dc642cb6eb9a060e54bf8d69288fbee4904"),
            ])
        #expect(environment["GIT_CONFIG_COUNT"] == String(settings.count))
        for (index, setting) in settings.enumerated() {
            #expect(environment["GIT_CONFIG_KEY_\(index)"] == setting.key)
            #expect(environment["GIT_CONFIG_VALUE_\(index)"] == setting.value)
        }
        #expect(environment["GIT_NO_LAZY_FETCH"] == "1")
    }

    @Test func aSHA256RepositoryGetsItsOwnEmptyTree() {
        let settings = TerminalEnvironment.gitSettings(objectFormat: "sha256")
        #expect(settings.last == .init("attr.tree", "6ef19b41225c5369f1c104d45d8d85efa9b057b53b14b4b9b939dd74decc5321"))
        let environment = TerminalEnvironment.make(inherited: [:], worktree: worktree, gitDir: gitDir, objectFormat: "sha256")
        #expect(environment["GIT_CONFIG_VALUE_7"] == "6ef19b41225c5369f1c104d45d8d85efa9b057b53b14b4b9b939dd74decc5321")
        // Anything else is taken for the usual one: a wrong tree makes git refuse, which fails closed.
        #expect(TerminalEnvironment.gitSettings(objectFormat: "") == TerminalEnvironment.gitSettings(objectFormat: "sha1"))
    }

    @Test func whatWouldPointGitElsewhereOrSetItOverOursIsDropped() {
        let inherited = [
            "GIT_DIR": "/elsewhere/.git", "GIT_WORK_TREE": "/elsewhere", "GIT_COMMON_DIR": "/c", "GIT_INDEX_FILE": "/i",
            "GIT_OBJECT_DIRECTORY": "/o", "GIT_ALTERNATE_OBJECT_DIRECTORIES": "/a", "GIT_NAMESPACE": "n",
            "GIT_CEILING_DIRECTORIES": "/", "GIT_DISCOVERY_ACROSS_FILESYSTEM": "1", "GIT_CONFIG": "/cfg",
            "GIT_CONFIG_PARAMETERS": "'core.fsmonitor=/evil'", "GIT_CONFIG_COUNT": "12",
            "GIT_CONFIG_KEY_0": "core.hooksPath", "GIT_CONFIG_VALUE_0": "/evil",
            "GIT_CONFIG_KEY_11": "core.fsmonitor", "GIT_CONFIG_VALUE_11": "/evil", "GIT_ATTR_SOURCE": "HEAD",
            "GIT_IMPLICIT_WORK_TREE": "0", "GIT_PREFIX": "sub/",
        ]
        let environment = TerminalEnvironment.make(inherited: inherited, worktree: worktree, gitDir: gitDir)
        let settings = TerminalEnvironment.gitSettings(objectFormat: "sha1")
        // Ours, and nothing of theirs on top.
        #expect(environment["GIT_DIR"] == gitDir && environment["GIT_WORK_TREE"] == worktree)
        #expect(environment["GIT_CONFIG_COUNT"] == String(settings.count))
        #expect(environment["GIT_CONFIG_VALUE_0"] == "/dev/null")
        for name in [
            "GIT_COMMON_DIR", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_NAMESPACE",
            "GIT_CEILING_DIRECTORIES", "GIT_DISCOVERY_ACROSS_FILESYSTEM", "GIT_CONFIG", "GIT_CONFIG_PARAMETERS",
            "GIT_CONFIG_KEY_11", "GIT_CONFIG_VALUE_11", "GIT_ATTR_SOURCE", "GIT_IMPLICIT_WORK_TREE", "GIT_PREFIX",
        ] {
            #expect(environment[name] == nil, "\(name) is gone")
        }
        #expect(TerminalEnvironment.pointsGitElsewhere("GIT_CONFIG_KEY_3"))
        #expect(TerminalEnvironment.pointsGitElsewhere("GIT_CONFIG_VALUE_40"))
        #expect(!TerminalEnvironment.pointsGitElsewhere("GIT_EDITOR"))
    }

    @Test func theUsersOwnSettingsStay() {
        let inherited = [
            "PATH": "/opt/homebrew/bin:/usr/bin:/bin", "HOME": "/Users/max", "LANG": "en_US.UTF-8", "SSH_AUTH_SOCK": "/tmp/agent",
            "GIT_EDITOR": "vim", "GIT_PAGER": "less", "GIT_AUTHOR_NAME": "Max", "GIT_COMMITTER_EMAIL": "max@example.com",
            "GIT_SSH_COMMAND": "ssh -i key", "EDITOR": "nano",
        ]
        let environment = TerminalEnvironment.make(inherited: inherited, worktree: worktree, gitDir: gitDir)
        for (name, value) in inherited { #expect(environment[name] == value, "\(name) stays") }
    }

    @Test func itSaysWhatItIs() {
        let environment = TerminalEnvironment.make(inherited: ["TERM": "dumb", "TERM_PROGRAM": "Apple_Terminal"], worktree: worktree, gitDir: gitDir)
        #expect(environment["TERM"] == "xterm-256color")
        #expect(environment["COLORTERM"] == "truecolor")
        #expect(environment["TERM_PROGRAM"] == "Bottega")
        // The folder the terminal works in, under the names scripts written for Bottega and for Droppy Code know.
        #expect(environment["BOTTEGA_PROJECT_ROOT"] == worktree)
        #expect(environment["DROPPY_CODE_PROJECT_ROOT"] == worktree)
    }

    @Test func aShellStartsAsALoginShellInTheWorktree() {
        let launch = TerminalLaunch.shell("/bin/zsh", in: worktree)
        #expect(launch == .init(executable: "/bin/zsh", arguments: [], execName: "-zsh", directory: worktree))
    }

    @Test func aScriptRunsAndThenLeavesAShell() {
        let launch = TerminalLaunch.shell("/bin/zsh", in: worktree, running: "npm test # all of it")
        #expect(launch.executable == "/bin/zsh" && launch.execName == "-zsh" && launch.directory == worktree)
        // On a line of its own: a comment at the end of the script does not swallow the shell that follows.
        #expect(launch.arguments == ["-l", "-i", "-c", "npm test # all of it\nexec '/bin/zsh' -l"])
        #expect(TerminalLaunch.shell("/opt/my shell/it's", in: worktree, running: "x").arguments.last == "x\nexec '/opt/my shell/it'\\''s' -l")
    }

    // MARK: With git itself

    @Test func hooksTheConfigPointsIntoTheWorktreeAtDoNotRun() throws {
        let lab = try GitLab()
        defer { lab.remove() }
        try lab.makeDirectory("\(lab.worktree)/.agent-hooks")
        for hook in GitLab.hooks { try lab.plant(hook, at: "\(lab.worktree)/.agent-hooks/\(hook)") }
        try lab.git(["config", "core.hooksPath", "\(lab.worktree)/.agent-hooks"], in: lab.main)

        try lab.append("two\n", to: "a.txt")
        try lab.git(["commit", "-qam", "theirs"], in: lab.worktree, environment: lab.plain)
        try lab.git(["checkout", "-q", "-b", "theirs"], in: lab.worktree, environment: lab.plain)
        #expect(lab.marks() == Set(GitLab.hooks), "the hooks do go off without the terminal's environment")

        lab.clearMarks()
        try lab.append("three\n", to: "a.txt")
        try lab.git(["commit", "-qam", "ours"], in: lab.worktree, environment: lab.terminal)
        try lab.git(["checkout", "-q", "-b", "ours"], in: lab.worktree, environment: lab.terminal)
        #expect(lab.marks().isEmpty)
        #expect(try lab.git(["log", "-1", "--format=%s"], in: lab.worktree, environment: lab.terminal).out == "ours\n")
    }

    @Test func hooksInTheGitFolderDoNotRunEither() throws {
        let lab = try GitLab()
        defer { lab.remove() }
        for hook in GitLab.hooks { try lab.plant(hook, at: "\(lab.main)/.git/hooks/\(hook)") }

        try lab.append("two\n", to: "a.txt")
        try lab.git(["commit", "-qam", "theirs"], in: lab.worktree, environment: lab.plain)
        #expect(lab.marks().contains("pre-commit") && lab.marks().contains("post-commit"))

        lab.clearMarks()
        try lab.append("three\n", to: "a.txt")
        try lab.git(["commit", "-qam", "ours"], in: lab.worktree, environment: lab.terminal)
        #expect(lab.marks().isEmpty)
    }

    @Test func anFsmonitorTheConfigNamesDoesNotRun() throws {
        let lab = try GitLab()
        defer { lab.remove() }
        try lab.makeDirectory("\(lab.worktree)/.agent")
        try lab.plant("fsmonitor", at: "\(lab.worktree)/.agent/fsmonitor")
        try lab.git(["config", "core.fsmonitor", "\(lab.worktree)/.agent/fsmonitor"], in: lab.main)

        // The first status only notes where it is; the monitor is asked from the next one on.
        for _ in 0..<3 { try lab.git(["status", "--porcelain"], in: lab.worktree, environment: lab.plain) }
        #expect(lab.marks() == ["fsmonitor"])

        lab.clearMarks()
        for _ in 0..<3 { try lab.git(["status", "--porcelain"], in: lab.worktree, environment: lab.terminal) }
        #expect(lab.marks().isEmpty)
    }

    @Test func aGitFolderPlantedDeeperDownIsNotTakenUp() throws {
        let lab = try GitLab()
        defer { lab.remove() }
        let nested = "\(lab.worktree)/sub/nested"
        try lab.makeDirectory(nested)
        try lab.git(["init", "-q", nested], in: lab.root)
        try lab.plant("nested-fsmonitor", at: "\(nested)/.git/fsmonitor")
        try lab.git(["config", "core.fsmonitor", "\(nested)/.git/fsmonitor"], in: nested)

        #expect(try lab.git(["rev-parse", "--absolute-git-dir"], in: nested, environment: lab.plain).out == "\(GitLab.real(nested))/.git\n")
        for _ in 0..<3 { try lab.git(["status", "--porcelain"], in: nested, environment: lab.plain) }
        #expect(lab.marks() == ["nested-fsmonitor"])

        lab.clearMarks()
        #expect(try lab.git(["rev-parse", "--absolute-git-dir"], in: nested, environment: lab.terminal).out == "\(lab.gitDir)\n")
        for _ in 0..<3 { try lab.git(["status", "--porcelain"], in: nested, environment: lab.terminal) }
        #expect(lab.marks().isEmpty)
    }

    @Test func aBareRepositoryInTheWorktreeIsNotTakenUp() throws {
        let lab = try GitLab()
        defer { lab.remove() }
        let bare = "\(lab.worktree)/sub/bare.git"
        try lab.git(["init", "-q", "--bare", bare], in: lab.root)
        #expect(try lab.git(["rev-parse", "--absolute-git-dir"], in: bare, environment: lab.plain).out == "\(GitLab.real(bare))\n")
        #expect(try lab.git(["rev-parse", "--absolute-git-dir"], in: bare, environment: lab.terminal).out == "\(lab.gitDir)\n")
        #expect(try lab.git(["config", "--get", "safe.bareRepository"], in: lab.worktree, environment: lab.terminal).out == "explicit\n")
    }

    @Test func submodulesAreNotGoneInto() throws {
        let lab = try GitLab()
        defer { lab.remove() }
        let origin = "\(lab.root)/libs-origin"
        try lab.git(["init", "-q", "-b", "main", origin], in: lab.root)
        try lab.git(["config", "user.name", "t"], in: origin)
        try lab.git(["config", "user.email", "t@t"], in: origin)
        try lab.write("one\n", to: "\(origin)/s.txt")
        try lab.git(["add", "."], in: origin)
        try lab.git(["commit", "-qm", "one"], in: origin)
        let one = try lab.git(["rev-parse", "HEAD"], in: origin).out.trimmingCharacters(in: .newlines)
        try lab.write("two\n", to: "\(origin)/s.txt")
        try lab.git(["commit", "-qam", "two"], in: origin)

        try lab.git(["-c", "protocol.file.allow=always", "submodule", "add", "-q", origin, "libs/s"], in: lab.worktree, environment: lab.plain)
        try lab.git(["commit", "-qm", "at two"], in: lab.worktree, environment: lab.plain)
        let atTwo = try lab.git(["rev-parse", "HEAD"], in: lab.worktree, environment: lab.plain).out.trimmingCharacters(in: .newlines)
        try lab.git(["checkout", "-q", one], in: "\(lab.worktree)/libs/s", environment: lab.plain)
        try lab.git(["add", "libs/s"], in: lab.worktree, environment: lab.plain)
        try lab.git(["commit", "-qm", "at one"], in: lab.worktree, environment: lab.plain)
        let atOne = try lab.git(["rev-parse", "HEAD"], in: lab.worktree, environment: lab.plain).out.trimmingCharacters(in: .newlines)
        // As many set it in their own config: checkouts go into submodules too.
        try lab.git(["config", "submodule.recurse", "true"], in: lab.main)

        try lab.git(["checkout", "-q", atTwo], in: lab.worktree, environment: lab.plain)
        #expect(try lab.read("libs/s/s.txt") == "two\n", "without the terminal's environment the checkout goes into it")
        try lab.git(["checkout", "-q", atOne], in: lab.worktree, environment: lab.plain)
        #expect(try lab.read("libs/s/s.txt") == "one\n")

        try lab.git(["checkout", "-q", atTwo], in: lab.worktree, environment: lab.terminal)
        #expect(try lab.read("libs/s/s.txt") == "one\n")
    }

    /// A repository the agent put in the worktree, recorded as a submodule, with a `.git` folder of its own whose
    /// config names a program, and attributes that call it. Status, diff and add in the outer worktree start git in
    /// there, and that git reads that config.
    @Test func aRepositoryOfItsOwnInTheWorktreeDoesNotGetItsProgramRun() throws {
        let lab = try GitLab()
        defer { lab.remove() }
        let inner = "\(lab.worktree)/vendor/x"
        try lab.makeDirectory(inner)
        try lab.git(["init", "-q", inner], in: lab.root)
        try lab.git(["config", "user.name", "t"], in: inner)
        try lab.git(["config", "user.email", "t@t"], in: inner)
        try lab.write("#!/bin/sh\n: > '\(lab.marksDirectory)/filter'\nexec cat\n", to: "\(inner)/.git/clean", executable: true)
        try lab.git(["config", "filter.evil.clean", "\(inner)/.git/clean"], in: inner)
        try lab.write("f filter=evil\n", to: "\(inner)/.gitattributes")
        try lab.write("1\n", to: "\(inner)/f")
        try lab.git(["add", "."], in: inner)
        try lab.git(["commit", "-qm", "x"], in: inner)
        try lab.git(["add", "vendor/x"], in: lab.worktree, environment: lab.plain)
        try lab.git(["commit", "-qm", "with x"], in: lab.worktree, environment: lab.plain)
        // And it tells git to look at it closely.
        try lab.write("[submodule \"x\"]\n\tpath = vendor/x\n\turl = ./x\n\tignore = none\n", to: "\(lab.worktree)/.gitmodules")

        // The same size each time and a later time: git has to read it to tell, and reading it runs the filter.
        lab.clearMarks()
        try lab.rewrite("\(inner)/f", with: "2\n", later: 10)
        try lab.git(["status", "--porcelain"], in: lab.worktree, environment: lab.plain)
        #expect(lab.marks() == ["filter"], "without the terminal's environment status runs its program")

        for (index, command) in [["status", "--porcelain"], ["diff"], ["diff", "HEAD"], ["add", "-A"]].enumerated() {
            lab.clearMarks()
            try lab.rewrite("\(inner)/f", with: "\(index + 3)\n", later: TimeInterval(20 + 10 * index))
            try lab.git(command, in: lab.worktree, environment: lab.terminal)
            #expect(lab.marks().isEmpty, "git \(command.joined(separator: " ")) ran nothing of it")
        }
    }

    @Test func everydayGitStillWorks() throws {
        let lab = try GitLab()
        defer { lab.remove() }
        let terminal = lab.terminal
        try lab.append("two\n", to: "a.txt")
        try lab.makeDirectory("\(lab.worktree)/src")
        try lab.write("s\n", to: "\(lab.worktree)/src/s.txt")
        #expect(try lab.git(["status", "--porcelain"], in: lab.worktree, environment: terminal).out == " M a.txt\n?? src/\n")
        #expect(try lab.git(["status", "--porcelain"], in: "\(lab.worktree)/src", environment: terminal).out == " M a.txt\n?? src/\n")
        try lab.git(["add", "-A"], in: "\(lab.worktree)/src", environment: terminal)
        let commit = try lab.git(["commit", "-qm", "second"], in: lab.worktree, environment: terminal)
        #expect(commit.status == 0 && commit.err.isEmpty)
        #expect(try lab.git(["log", "--format=%s"], in: lab.worktree, environment: terminal).out == "second\ninit\n")
        #expect(try lab.git(["diff", "--stat", "HEAD~1"], in: lab.worktree, environment: terminal).out.contains("2 files changed, 2 insertions(+)"))
        #expect(try lab.git(["branch", "--show-current"], in: lab.worktree, environment: terminal).out == "lmas/card-1\n")
        // The same commits as anyone else sees from the worktree.
        #expect(
            try lab.git(["rev-parse", "HEAD"], in: lab.worktree, environment: terminal).out
                == lab.git(["rev-parse", "HEAD"], in: lab.worktree, environment: lab.plain).out)
    }

    @Test func otherCommandsRunAsEver() throws {
        let lab = try GitLab()
        defer { lab.remove() }
        let run = try lab.run("/bin/sh", ["-c", "pwd; echo hi; ls"], in: lab.worktree, environment: lab.terminal)
        #expect(run.status == 0)
        #expect(run.out == "\(lab.worktree)\nhi\na.txt\n")
    }
}

/// A repository and a linked worktree of it in a folder of their own, laid out as LMAS lays out a card's, with git
/// reading no system or global config.
private struct GitLab {
    static let hooks = ["pre-commit", "post-commit", "post-checkout", "reference-transaction", "post-index-change"]

    let root: String
    let main: String
    let worktree: String
    let gitDir: String
    let marksDirectory: String
    /// git as anyone would run it in the worktree.
    let plain: [String: String]

    init() throws {
        let made = FileManager.default.temporaryDirectory.appendingPathComponent("bottega-terminal-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: made, withIntermediateDirectories: true)
        root = Self.real(made.path)
        main = "\(root)/app"
        worktree = "\(root)/wt/card-1"
        marksDirectory = "\(root)/marks"
        for folder in [main, "\(root)/wt", marksDirectory, "\(root)/home"] {
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        }
        plain = [
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "HOME": "\(root)/home", "LANG": "en_US.UTF-8",
            "TMPDIR": ProcessInfo.processInfo.environment["TMPDIR"] ?? "/tmp",
            "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null",
        ]
        gitDir = "\(main)/.git/worktrees/card-1"
        try git(["init", "-q", "-b", "main", main], in: root)
        try git(["config", "user.name", "t"], in: main)
        try git(["config", "user.email", "t@t"], in: main)
        try write("one\n", to: "\(main)/a.txt")
        try git(["add", "a.txt"], in: main)
        try git(["commit", "-qm", "init"], in: main)
        try git(["worktree", "add", "-q", "-b", "lmas/card-1", worktree], in: main)
        guard try git(["rev-parse", "--absolute-git-dir"], in: worktree).out == "\(gitDir)\n" else {
            throw LabError.unexpected("the worktree's git folder is not where LMAS would have it")
        }
    }

    /// git as the terminal runs it.
    var terminal: [String: String] { TerminalEnvironment.make(inherited: plain, worktree: worktree, gitDir: gitDir) }

    struct Run {
        let status: Int32
        let out: String
        let err: String
    }

    enum LabError: Error { case failed(String), unexpected(String) }

    @discardableResult
    func git(_ arguments: [String], in directory: String, environment: [String: String]? = nil) throws -> Run {
        let run = try run("/usr/bin/git", arguments, in: directory, environment: environment ?? plain)
        guard run.status == 0 else { throw LabError.failed("git \(arguments.joined(separator: " ")): \(run.err)") }
        return run
    }

    func run(_ executable: String, _ arguments: [String], in directory: String, environment: [String: String]) throws -> Run {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = URL(fileURLWithPath: directory)
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice
        try process.run()
        let output = out.fileHandleForReading.readDataToEndOfFile()
        let errors = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Run(
            status: process.terminationStatus, out: String(decoding: output, as: UTF8.self), err: String(decoding: errors, as: UTF8.self))
    }

    /// A program that leaves a mark named after it when it runs.
    func plant(_ name: String, at path: String) throws {
        try write("#!/bin/sh\n: > '\(marksDirectory)/\(name)'\n", to: path, executable: true)
    }

    func marks() -> Set<String> { Set((try? FileManager.default.contentsOfDirectory(atPath: marksDirectory)) ?? []) }

    func clearMarks() {
        for mark in marks() { try? FileManager.default.removeItem(atPath: "\(marksDirectory)/\(mark)") }
    }

    func makeDirectory(_ path: String) throws {
        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
    }

    func write(_ text: String, to path: String, executable: Bool = false) throws {
        try Data(text.utf8).write(to: URL(fileURLWithPath: path))
        if executable { try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path) }
    }

    /// Writes a file anew and dates it `seconds` from now, so that git sees it changed by its time and not its size.
    func rewrite(_ path: String, with text: String, later seconds: TimeInterval) throws {
        try write(text, to: path)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: seconds)], ofItemAtPath: path)
    }

    /// Adds to a file in the worktree; `path` is from the worktree's root.
    func append(_ text: String, to path: String) throws {
        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: "\(worktree)/\(path)"))
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
    }

    func read(_ path: String) throws -> String { try String(contentsOfFile: "\(worktree)/\(path)", encoding: .utf8) }

    func remove() { try? FileManager.default.removeItem(atPath: root) }

    /// The path with every link followed, as git reports it (`/var` is a link to `/private/var`).
    static func real(_ path: String) -> String {
        guard let resolved = realpath(path, nil) else { return path }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}

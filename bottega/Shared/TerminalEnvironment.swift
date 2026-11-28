// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Foundation

// The terminal a line opens in its worktree, on this Mac only (vault Bottega-6 D7, Bottega-8 A3). The worktree is the
// agent's and so is everything in it; what the terminal's environment sees to is that git there reads nothing the
// agent wrote as instructions: it is pinned to the worktree's own git folder (which LMAS keeps the agent out of), runs
// no hooks and no fsmonitor, does not go into submodules, and takes no attributes from the worktree, so a repository
// the agent planted in it cannot get git to run the program its own config names.

/// One setting git takes over every config file it reads.
struct GitSetting: Equatable, Sendable {
    let key: String
    let value: String

    init(_ key: String, _ value: String) {
        self.key = key
        self.value = value
    }
}

enum TerminalEnvironment {
    /// What git is told through `GIT_CONFIG_COUNT`, in this order. It counts as given on git's command line, over
    /// every config file, and git hands it on to the git it starts in a submodule.
    static func gitSettings(objectFormat: String) -> [GitSetting] {
        [
            // Hooks: in the git folder, or wherever the config points.
            GitSetting("core.hooksPath", "/dev/null"),
            // A program git asks what changed.
            GitSetting("core.fsmonitor", "false"),
            // A bare repository planted in the worktree.
            GitSetting("safe.bareRepository", "explicit"),
            // Submodules: checkout, reset and the like going into them, and status and diff looking inside them.
            GitSetting("submodule.recurse", "false"),
            GitSetting("diff.ignoreSubmodules", "all"),
            GitSetting("fetch.recurseSubmodules", "false"),
            GitSetting("push.recurseSubmodules", "no"),
            // Attributes from an empty tree instead of the worktree's .gitattributes: a repository of its own in the
            // worktree can say `ignore = none` in .gitmodules, and add -A goes in regardless; the git started in there
            // reads that repository's config, and its attributes would hand files to a filter that config names. Your
            // own attributes file (core.attributesFile) still counts. Tested in TerminalEnvironmentTests.
            GitSetting("attr.tree", emptyTree(objectFormat: objectFormat)),
        ]
    }

    /// The tree with nothing in it, which every repository has without storing it.
    static func emptyTree(objectFormat: String) -> String {
        objectFormat == "sha256"
            ? "6ef19b41225c5369f1c104d45d8d85efa9b057b53b14b4b9b939dd74decc5321"
            : "4b825dc642cb6eb9a060e54bf8d69288fbee4904"
    }

    /// Variables from the login shell that would point git at another repository, or set config over ours
    /// (`GIT_CONFIG_PARAMETERS` is read after `GIT_CONFIG_COUNT` and wins). The rest of `GIT_*`, such as the editor,
    /// the pager or the author's name, are the user's own and stay.
    private static let elsewhere: Set<String> = [
        "GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY",
        "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_NAMESPACE", "GIT_CEILING_DIRECTORIES", "GIT_DISCOVERY_ACROSS_FILESYSTEM",
        "GIT_IMPLICIT_WORK_TREE", "GIT_PREFIX", "GIT_CONFIG", "GIT_CONFIG_PARAMETERS", "GIT_CONFIG_COUNT", "GIT_ATTR_SOURCE",
    ]

    static func pointsGitElsewhere(_ name: String) -> Bool {
        elsewhere.contains(name) || name.hasPrefix("GIT_CONFIG_KEY_") || name.hasPrefix("GIT_CONFIG_VALUE_")
    }

    /// The terminal's environment: the login shell's (`LoginEnvironment.current`), less what would point git elsewhere,
    /// plus git pinned to this worktree and told the settings above.
    static func make(inherited: [String: String], worktree: String, gitDir: String, objectFormat: String = "sha1") -> [String: String] {
        var environment = inherited.filter { !pointsGitElsewhere($0.key) }
        environment["GIT_DIR"] = gitDir
        environment["GIT_WORK_TREE"] = worktree
        let settings = gitSettings(objectFormat: objectFormat)
        environment["GIT_CONFIG_COUNT"] = String(settings.count)
        for (index, setting) in settings.enumerated() {
            environment["GIT_CONFIG_KEY_\(index)"] = setting.key
            environment["GIT_CONFIG_VALUE_\(index)"] = setting.value
        }
        // A planted repository that says its objects are elsewhere would have git fetch them, running the program its
        // config names to do it.
        environment["GIT_NO_LAZY_FETCH"] = "1"
        environment["TERM"] = "xterm-256color"
        environment["COLORTERM"] = "truecolor"
        environment["TERM_PROGRAM"] = "Bottega"
        // The folder the terminal works in, under the name scripts written for Bottega know and the one scripts written
        // for Droppy Code know.
        environment["BOTTEGA_PROJECT_ROOT"] = worktree
        environment["DROPPY_CODE_PROJECT_ROOT"] = worktree
        return environment
    }
}

/// How the terminal's shell is started.
struct TerminalLaunch: Equatable, Sendable {
    let executable: String
    let arguments: [String]
    /// What the shell is told it is called: a leading dash makes it a login shell.
    let execName: String
    let directory: String

    /// The user's shell in the worktree; with a command, the shell runs it and then becomes a shell of its own again,
    /// so the tab stays open on what it printed.
    static func shell(_ shell: String, in directory: String, running command: String? = nil) -> TerminalLaunch {
        let name = "-" + (shell.split(separator: "/").last.map(String.init) ?? shell)
        guard let command else { return TerminalLaunch(executable: shell, arguments: [], execName: name, directory: directory) }
        // On a line of its own, so that a comment at the end of the command does not take the rest with it.
        let then = "exec \(quoted(shell)) -l"
        return TerminalLaunch(executable: shell, arguments: ["-l", "-i", "-c", "\(command)\n\(then)"], execName: name, directory: directory)
    }

    /// In single quotes, as every shell reads them.
    private static func quoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

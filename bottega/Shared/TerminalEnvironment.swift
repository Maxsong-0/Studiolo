// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Foundation

// 红灯用的空壳：接口先立起来，用例先红，再换成真的实现。

struct GitSetting: Equatable, Sendable {
    let key: String
    let value: String

    init(_ key: String, _ value: String) {
        self.key = key
        self.value = value
    }
}

enum TerminalEnvironment {
    static func gitSettings(objectFormat: String) -> [GitSetting] { [] }

    static func pointsGitElsewhere(_ name: String) -> Bool { false }

    static func make(inherited: [String: String], worktree: String, gitDir: String, objectFormat: String = "sha1") -> [String: String] {
        inherited
    }
}

struct TerminalLaunch: Equatable, Sendable {
    let executable: String
    let arguments: [String]
    let execName: String
    let directory: String

    static func shell(_ shell: String, in directory: String, running command: String? = nil) -> TerminalLaunch {
        TerminalLaunch(executable: shell, arguments: [], execName: shell, directory: directory)
    }
}

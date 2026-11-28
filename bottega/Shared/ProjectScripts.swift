// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Foundation

// The scripts a worktree's own file lists, which the terminal drawer offers to run (vault Bottega-6 D7). The file is in
// the agent's worktree, so the agent can write it: it is read warily, and nothing in it runs before the user has seen
// the command and said yes (`ScriptApprovals`, `ScriptStep`).

/// One script a file lists. Its name is how the user picks it and how its terminal tab is known.
struct WorktreeScript: Equatable, Sendable, Identifiable {
    let name: String
    let command: String
    /// A word the upstream app knew (`test`, `build`…) or an SF Symbol's name; nil when it gives none.
    let icon: String?

    var id: String { name }
}

enum WorktreeScripts {
    /// Looked for in this order at the worktree's root: Bottega's, then the one Droppy Code wrote, which reads the same.
    static let fileNames = ["bottega.json", "droppy-code.json"]
    /// More than any list of scripts needs: a bigger file is not read at all.
    static let largest = 256 * 1024

    enum Problem: Equatable, Sendable {
        /// A link, a folder, anything but a file of its own.
        case notAPlainFile
        /// A file, but not one this app may open or read: its permissions, say (review F9).
        case cannotOpen
        case tooBig
        /// Not a JSON object, or its `scripts` is not a list.
        case notScripts
    }

    enum Reading: Equatable, Sendable {
        case noFile
        case listed(file: String, [WorktreeScript])
        case unreadable(file: String, Problem)
    }

    /// The scripts, in the file's order. An entry with no name or no command is left out, and so is a second one by a
    /// name already listed, so that nothing can slip in under a name the user said yes to. Nil when the file is not
    /// one at all; a file with no `scripts` lists none.
    static func parse(_ data: Data) -> [WorktreeScript]? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        guard let entries = root["scripts"] else { return [] }
        guard let list = entries as? [Any] else { return nil }
        var seen: Set<String> = []
        return list.compactMap { entry -> WorktreeScript? in
            guard let fields = entry as? [String: Any], let name = fields["name"] as? String, !name.isEmpty,
                let command = fields["command"] as? String, seen.insert(name).inserted
            else { return nil }
            return WorktreeScript(name: name, command: command, icon: fields["icon"] as? String)
        }
    }

    /// How much there is of a command, said next to it: lines of it can sit out of view below the first. Only a line
    /// feed starts a line where the command is shown (`UntrustedText.revealing` writes out the other breaks).
    static func size(of command: String) -> String {
        let lines = command.unicodeScalars.filter { $0 == "\n" }.count + 1
        let characters = command.count
        return "\(lines) \(lines == 1 ? "line" : "lines"), \(characters) \(characters == 1 ? "character" : "characters")"
    }

    /// The first of the two files that is there. One that is there but cannot be read is said to be so; the other is
    /// not looked at then, or a link or a broken file could swap in a list of the agent's choosing.
    static func read(in worktree: String) -> Reading {
        for name in fileNames {
            switch contents(of: "\(worktree)/\(name)") {
            case .absent: continue
            case .refused(let problem): return .unreadable(file: name, problem)
            case .read(let data):
                guard let scripts = parse(data) else { return .unreadable(file: name, .notScripts) }
                return .listed(file: name, scripts)
            }
        }
        return .noFile
    }

    private enum Contents {
        case absent
        case refused(Problem)
        case read(Data)
    }

    /// Opens the file itself, never what a link points at, and checks what was opened: no gap between looking and
    /// reading for the file to be swapped in.
    private static func contents(of path: String) -> Contents {
        let descriptor = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else {
            let failure = errno
            if failure == ENOENT || failure == ENOTDIR { return .absent }
            // Denied is said as it is; anything else (a link, which O_NOFOLLOW will not open) is not a file to read.
            return .refused(failure == EACCES || failure == EPERM ? .cannotOpen : .notAPlainFile)
        }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return .refused(.notAPlainFile) }
        guard info.st_size <= largest else { return .refused(.tooBig) }
        guard let data = try? handle.read(upToCount: largest + 1) ?? Data() else { return .refused(.cannotOpen) }
        guard data.count <= largest else { return .refused(.tooBig) }
        return .read(data)
    }
}

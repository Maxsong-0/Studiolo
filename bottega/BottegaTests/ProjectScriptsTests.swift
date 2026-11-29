// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.
import Foundation
import Testing

/// The scripts a worktree's own file lists (vault Bottega-6 D7). The file is the agent's to write, so it is read
/// warily: only a plain file at the worktree's root, not through a link, not a huge one.
struct ProjectScriptsTests {
    // MARK: What a file says

    @Test func theFileReadsAsTheUpstreamAppWroteIt() throws {
        let data = Data(
            #"""
            {"scripts": [
              {"name": "Test", "command": "npm test", "icon": "test"},
              {"name": "Serve", "command": "npm run dev"},
              {"name": "", "command": "nameless"},
              {"name": "No command"},
              {"command": "no name"},
              {"name": "Test", "command": "a second Test"},
              "not even an object"
            ], "other": true}
            """#.utf8)
        #expect(
            WorktreeScripts.parse(data) == [
                .init(name: "Test", command: "npm test", icon: "test"),
                .init(name: "Serve", command: "npm run dev", icon: nil),
            ])
    }

    /// Said next to the command, which can run on below what its box shows.
    @Test func aCommandSaysHowLongItIs() {
        #expect(WorktreeScripts.size(of: "npm test") == "1 line, 8 characters")
        #expect(WorktreeScripts.size(of: "x") == "1 line, 1 character")
        #expect(WorktreeScripts.size(of: "a\n\n\n\nrm -rf x") == "5 lines, 13 characters")
        // A carriage return is written out, not a break; with its line feed it is one character.
        #expect(WorktreeScripts.size(of: "a\r\nb") == "2 lines, 3 characters")
        #expect(WorktreeScripts.size(of: "a\rb") == "1 line, 3 characters")
        #expect(WorktreeScripts.size(of: "") == "1 line, 0 characters")
    }

    @Test func aFileWithNoScriptsListsNone() {
        #expect(WorktreeScripts.parse(Data(#"{"name": "x"}"#.utf8)) == [])
        #expect(WorktreeScripts.parse(Data(#"{"scripts": []}"#.utf8)) == [])
    }

    @Test func aFileThatDoesNotReadAsOneIsUnreadable() {
        #expect(WorktreeScripts.parse(Data("not json".utf8)) == nil)
        #expect(WorktreeScripts.parse(Data(#"["a list"]"#.utf8)) == nil)
        #expect(WorktreeScripts.parse(Data(#"{"scripts": {"name": "x"}}"#.utf8)) == nil)
        #expect(WorktreeScripts.parse(Data()) == nil)
    }

    // MARK: Which file, and how

    @Test func bottegasFileComesFirst() throws {
        let folder = try Folder()
        defer { folder.remove() }
        try folder.write(#"{"scripts":[{"name":"Old","command":"old"}]}"#, to: "droppy-code.json")
        #expect(WorktreeScripts.read(in: folder.path) == .listed(file: "droppy-code.json", [.init(name: "Old", command: "old", icon: nil)]))
        try folder.write(#"{"scripts":[{"name":"New","command":"new"}]}"#, to: "bottega.json")
        #expect(WorktreeScripts.read(in: folder.path) == .listed(file: "bottega.json", [.init(name: "New", command: "new", icon: nil)]))
    }

    @Test func noFileListsNothing() throws {
        let folder = try Folder()
        defer { folder.remove() }
        #expect(WorktreeScripts.read(in: folder.path) == .noFile)
    }

    @Test func aLinkIsNotFollowedAndDoesNotFallBackToTheOtherFile() throws {
        let folder = try Folder()
        defer { folder.remove() }
        try folder.write(#"{"scripts":[{"name":"Far","command":"far"}]}"#, to: "elsewhere.json")
        try folder.write(#"{"scripts":[{"name":"Old","command":"old"}]}"#, to: "droppy-code.json")
        try FileManager.default.createSymbolicLink(atPath: "\(folder.path)/bottega.json", withDestinationPath: "\(folder.path)/elsewhere.json")
        #expect(WorktreeScripts.read(in: folder.path) == .unreadable(file: "bottega.json", .notAPlainFile))
    }

    @Test func aFolderByThatNameIsNotAFile() throws {
        let folder = try Folder()
        defer { folder.remove() }
        try FileManager.default.createDirectory(atPath: "\(folder.path)/bottega.json", withIntermediateDirectories: false)
        #expect(WorktreeScripts.read(in: folder.path) == .unreadable(file: "bottega.json", .notAPlainFile))
    }

    @Test func aPipeByThatNameIsNotAFileAndDoesNotFallBackToTheOtherFile() throws {
        // A named pipe opens and reads (as nothing, with no writer) the way a file does, unlike a folder: only its
        // type says it is not a file. Waiting on one would also hang the app, which the non-blocking open prevents.
        let folder = try Folder()
        defer { folder.remove() }
        try folder.write(#"{"scripts":[{"name":"Old","command":"old"}]}"#, to: "droppy-code.json")
        #expect(mkfifo("\(folder.path)/bottega.json", 0o600) == 0)
        #expect(WorktreeScripts.read(in: folder.path) == .unreadable(file: "bottega.json", .notAPlainFile))
    }

    /// A file this app may not open is said to be one, not taken for a link or a folder (review F9). Nor does it fall
    /// back to the other file.
    @Test func aFileThatCannotBeOpenedSaysSo() throws {
        let folder = try Folder()
        defer { folder.remove() }
        try folder.write(#"{"scripts":[{"name":"Old","command":"old"}]}"#, to: "droppy-code.json")
        try folder.write(#"{"scripts":[{"name":"Shut","command":"shut"}]}"#, to: "bottega.json")
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: "\(folder.path)/bottega.json")
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: "\(folder.path)/bottega.json") }
        #expect(WorktreeScripts.read(in: folder.path) == .unreadable(file: "bottega.json", .cannotOpen))
    }

    /// The largest file read is exactly 256 KiB; a byte more is not read at all (review F11).
    @Test func theLargestIsReadAndAByteMoreIsNot() throws {
        let folder = try Folder()
        defer { folder.remove() }
        let body = #"{"scripts":[{"name":"Edge","command":"edge"}]}"#
        let padding = String(repeating: " ", count: WorktreeScripts.largest - body.utf8.count)
        try folder.write(body + padding, to: "bottega.json")
        #expect(try FileManager.default.attributesOfItem(atPath: "\(folder.path)/bottega.json")[.size] as? Int == WorktreeScripts.largest)
        #expect(WorktreeScripts.read(in: folder.path) == .listed(file: "bottega.json", [.init(name: "Edge", command: "edge", icon: nil)]))
        try folder.write(body + padding + " ", to: "bottega.json")
        #expect(WorktreeScripts.read(in: folder.path) == .unreadable(file: "bottega.json", .tooBig))
    }

    @Test func aHugeFileIsNotRead() throws {
        let folder = try Folder()
        defer { folder.remove() }
        let padding = String(repeating: " ", count: WorktreeScripts.largest)
        try folder.write(#"{"scripts":[{"name":"Big","command":"big"}]}"# + padding, to: "bottega.json")
        #expect(WorktreeScripts.read(in: folder.path) == .unreadable(file: "bottega.json", .tooBig))
        try folder.write(#"{"scripts":[{"name":"Big","command":"big"}]}"#, to: "bottega.json")
        #expect(WorktreeScripts.read(in: folder.path) == .listed(file: "bottega.json", [.init(name: "Big", command: "big", icon: nil)]))
    }

    @Test func aBrokenFileSaysSo() throws {
        let folder = try Folder()
        defer { folder.remove() }
        try folder.write(#"{"scripts": [ {"name": "half"#, to: "bottega.json")
        #expect(WorktreeScripts.read(in: folder.path) == .unreadable(file: "bottega.json", .notScripts))
    }

    @Test func aWorktreeThatIsNotThereSaysSo() {
        #expect(WorktreeScripts.read(in: "/nowhere/\(UUID().uuidString)") == .noFile)
    }
}

/// A folder of its own for one test.
struct Folder {
    let path: String

    init() throws {
        let made = FileManager.default.temporaryDirectory.appendingPathComponent("bottega-scripts-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: made, withIntermediateDirectories: true)
        path = made.path
    }

    func write(_ text: String, to name: String) throws {
        try Data(text.utf8).write(to: URL(fileURLWithPath: "\(path)/\(name)"))
    }

    func remove() { try? FileManager.default.removeItem(atPath: path) }
}

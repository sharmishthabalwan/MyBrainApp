import Foundation

private struct CheckFailure: Error, CustomStringConvertible { var description: String }

@main
struct VaultFoundationChecks {
    static let library = UUID(uuidString: "11111111-1111-4111-8111-111111111111")!
    static let note = UUID(uuidString: "22222222-2222-4222-8222-222222222222")!
    static let catalogue = [VaultArea(id: "work", name: "Work"), VaultArea(id: "home", name: "Home")]

    static func require(_ condition: @autoclosure () throws -> Bool, _ message: String = "Assertion failed") throws {
        if try !condition() { throw CheckFailure(description: message) }
    }
    static func rejects(_ action: () throws -> Void) throws {
        do { try action() } catch is VaultError { return }
        throw CheckFailure(description: "Expected a validation error")
    }
    static func document(title: String = "River walk", body: String = "Walk by the river.\n", areas: String = "[Work]", extra: String = "") throws -> VaultDocument {
        try VaultDocument(Data("---\njot_format: jot.vault.v1\njot_id: \(note.uuidString)\njot_library_id: \(library.uuidString)\ntitle: \(title)\nareas: \(areas)\npinned: false\n\(extra)---\n\(body)".utf8))
    }
    static func candidate(_ doc: VaultDocument, path: String = "Notes/note.md") -> VaultCandidate {
        VaultCandidate(path: path, document: doc)
    }
    static func state(_ doc: VaultDocument, protected: String = "audio-and-transcripts-v1") throws -> VaultState {
        try VaultScan.state(candidate(doc), catalogue: catalogue, protectedState: protected)
    }
    static func plan(_ original: VaultDocument, _ local: VaultState?, _ remote: VaultDocument?, path: String = "Notes/note.md", base: Bool = true, protected: String = "audio-and-transcripts-v1") throws -> VaultPlan {
        let baseValue = try base ? VaultBase(libraryID: library, noteID: note, state: state(original), path: "Notes/note.md", documentBytes: original.bytes) : nil
        return try VaultPlanner.plan(libraryID: library, noteID: note, base: baseValue, local: local,
                                     external: remote.map { candidate($0, path: path) },
                                     externalState: remote.map { try state($0, protected: protected) }, catalogue: catalogue)
    }

    static func main() throws {
        var passed = 0, failed = 0
        func check(_ name: String, _ body: () throws -> Void) {
            do { try body(); passed += 1; print("PASS \(name)") }
            catch { failed += 1; print("FAIL \(name): \(error)") }
        }
        check("Exact Unicode, Markdown, unknown properties and comments round-trip") {
            let body = "मराठी café 👩🏽‍💻\n\n| A | B |\n| - | - |\n| 1 | 2 |\n\n[[Other note]] ![[photo.png]]\n```swift\nlet x = 1\n```\n<div>Raw HTML</div>\n"
            let doc = try document(body: body, extra: "# Keep me\naliases:\n  - Riverside\ncustom:\n  nested: keep\n")
            try require(doc.fields.body == body)
            try require(try doc.updating(doc.fields) == doc.bytes)
        }
        check("CRLF, BOM and no final body newline stay exact") {
            let normal = try document(body: "Last line")
            let bytes = Data(("\u{feff}" + String(decoding: normal.bytes, as: UTF8.self).replacingOccurrences(of: "\n", with: "\r\n")).utf8)
            let doc = try VaultDocument(bytes)
            try require(doc.fields.body == "Last line", "CRLF body")
            try require(try doc.updating(doc.fields) == bytes, "CRLF no-op")
            var fields = doc.fields; fields.title = "Changed"
            let edited = try doc.updating(fields)
            try require(String(decoding: edited, as: UTF8.self).hasPrefix("\u{feff}---\r\n"), "CRLF BOM prefix: " + String(decoding: edited, as: UTF8.self).debugDescription)
            try require(try VaultDocument(edited).fields == fields, "CRLF edit values")
        }
        check("Optional title stays empty; filename never supplies it") {
            let doc = try document(title: "\"\"")
            try require(doc.fields.title.isEmpty)
            let scan = try VaultScan.inspect([VaultInput(path: "My invented title.md", bytes: doc.bytes)], libraryID: library)
            try require(scan.managed[note]?.document.fields.title == "")
        }
        check("Update supported fields preserves body and unfamiliar metadata") {
            let doc = try document(extra: "aliases: [Riverside]\ncustom: |\n  keep every byte\n# trailing comment\n")
            var fields = doc.fields; fields.title = "A: new # title"; fields.areas = ["Home", "Work"]; fields.pinned = true
            let bytes = try doc.updating(fields), text = String(decoding: bytes, as: UTF8.self)
            try require(text.contains("aliases: [Riverside]\ncustom: |\n  keep every byte\n# trailing comment\n"))
            try require(try VaultDocument(bytes).fields == fields)
            try require(doc.bytes != bytes)
        }
        check("Block lists, inline comments and explicit clears") {
            let doc = try document(areas: "# Areas comment\n  - Work # first\n  # between\n  - 'Home' # second", extra: "other: true\n")
            try require(doc.fields.areas == ["Work", "Home"])
            var fields = doc.fields; fields.areas = []; fields.pinned = true
            let changed = try doc.updating(fields), text = String(decoding: changed, as: UTF8.self)
            for comment in ["# Areas comment", "# first", "# between", "# second"] { try require(text.contains(comment)) }
            try require(text.range(of: "# first")!.lowerBound < text.range(of: "# second")!.lowerBound)
            try require(try VaultDocument(changed).fields.areas == [])
        }
        check("Obsidian indentless list and quoted comma/apostrophe/hash") {
            let doc = try document(title: "'River''s edge #1'", areas: "\n- Work\n- Home")
            try require(doc.fields.title == "River's edge #1" && doc.fields.areas == ["Work", "Home"])
            let flow = try document(areas: "[\"One, two\", 'Three # four', 'It''s fine',]")
            try require(flow.fields.areas == ["One, two", "Three # four", "It's fine"])
        }
        check("Plain apostrophes and quoted hash/comma values retain correct comments") {
            let doc = try document(title: "River's edge # title comment", areas: "[Work, 'Home'] # list comment")
            try require(doc.fields.title == "River's edge" && doc.fields.areas == ["Work", "Home"])
            var fields = doc.fields; fields.title = "Changed"
            let output = String(decoding: try doc.updating(fields), as: UTF8.self)
            try require(output.contains("# title comment") && output.contains("# list comment"))
            let quoted = try document(title: "\"A # B\" # actual comment", areas: "['Home, # one', Work]")
            try require(quoted.fields.title == "A # B" && quoted.fields.areas == ["Home, # one", "Work"])
        }
        check("Quoted owned keys preserve spelling and inline comments") {
            let bytes = try document().bytes
            let doc = try VaultDocument(Data(String(decoding: bytes, as: UTF8.self).replacingOccurrences(of: "title: River walk", with: "'title': River walk # keep").utf8))
            var f = doc.fields; f.title = "New"
            try require(String(decoding: try doc.updating(f), as: UTF8.self).contains("'title': \"New\" # keep"))
        }
        check("New external note is previewed and identity assigned explicitly") {
            let doc = try VaultDocument(Data("---\naliases: [River]\n---\nExternal body\n".utf8))
            let scan = try VaultScan.inspect([VaultInput(path: "Inbox/new.md", bytes: doc.bytes)], libraryID: library)
            try require(scan.proposedImports.count == 1 && scan.managed.isEmpty && doc.noteID == nil)
            let assigned = try VaultDocument(doc.updating(doc.fields, assigning: (note, library)))
            try require(assigned.noteID == note && assigned.libraryID == library)
            try require(assigned.fields == doc.fields)
            try require(String(decoding: assigned.bytes, as: UTF8.self).contains("aliases: [River]"))
        }
        check("Plain Markdown without frontmatter can be previewed") {
            let body = "# Existing heading\n\nBody."
            let doc = try VaultDocument(Data(body.utf8))
            try require(doc.fields.body == body && doc.fields.title.isEmpty)
            let assigned = try VaultDocument(doc.updating(doc.fields, assigning: (note, library)))
            try require(assigned.fields.body == body && assigned.fields.title.isEmpty)
        }
        check("Managed identities cannot be replaced") {
            let doc = try document()
            try rejects { _ = try doc.updating(doc.fields, assigning: (UUID(), library)) }
        }
        check("Malformed/partial/wrong format identity is rejected") {
            for replacement in ["jot_format: jot.snapshot.v1", "jot_format: future", "jot_format: \"\""] {
                let text = String(decoding: try document().bytes, as: UTF8.self).replacingOccurrences(of: "jot_format: jot.vault.v1", with: replacement)
                try rejects { _ = try VaultDocument(Data(text.utf8)) }
            }
            try rejects { _ = try VaultDocument(Data("---\njot_id: bad\n---\nBody".utf8)) }
        }
        check("Duplicate keys, including quoted keys, never overwrite") {
            try rejects { _ = try document(extra: "'title': Another\n") }
            try rejects { _ = try document(extra: "custom: one\ncustom: two\n") }
        }
        check("Malformed YAML owned values, merges and unsupported constructs rejected") {
            for title in ["*alias", "&anchor value", "!!str value", "|\n  multiline", "[one]", "{x: y}", "null", "12", "\"bad escape \\q\""] {
                try rejects { _ = try document(title: title) }
            }
            try rejects { _ = try document(extra: "<<: *defaults\n") }
            try rejects { _ = try document(areas: "[Work,,Home]") }
            try rejects { _ = try document(areas: "[Work, Work]") }
            try rejects { _ = try document(areas: "[Work", extra: "") }
        }
        check("Missing owned values require review, not silent clearing") {
            let text = String(decoding: try document().bytes, as: UTF8.self).replacingOccurrences(of: "pinned: false\n", with: "")
            try rejects { _ = try VaultDocument(Data(text.utf8)) }
        }
        check("Invalid UTF8, incomplete header, nul and size limits") {
            try rejects { _ = try VaultDocument(Data([0xff, 0xfe])) }
            try rejects { _ = try VaultDocument(Data("---\ntitle: Missing end".utf8)) }
            try rejects { _ = try VaultDocument(Data("Body\0bad".utf8)) }
            try rejects { _ = try VaultDocument(Data(repeating: 65, count: VaultDocument.maximumBytes + 1)) }
            try rejects { _ = try document(extra: "custom: \"" + String(repeating: "x", count: 65536) + "\"\n") }
            try rejects { _ = try document(extra: "custom:\n" + String(repeating: " ", count: 65) + "deep: value\n") }
        }
        check("Resolve Areas by stable ID; unknown and ambiguous names are blocked") {
            let doc = try document(areas: "[work, HOME]")
            try require(try state(doc).areaIDs == ["home", "work"])
            try rejects { _ = try state(document(areas: "[Travel]")) }
            try rejects { _ = try VaultScan.state(candidate(doc), catalogue: catalogue + [VaultArea(id: "duplicate", name: "Wórk")], protectedState: "audio") }
            try rejects { _ = try state(document(areas: "[Work, work]")) }
        }
        check("Paths reject traversal, absolute, separators and deep nesting") {
            for path in ["../note.md", "/note.md", "Notes//note.md", "Notes/./a.md", "Notes/../../a.md", "C:\\note.md", "Notes/a\n.md", "Notes/a\0.md", String(repeating: "a/", count: 16) + "note.md"] {
                try rejects { _ = try VaultScan.safeComponents(path) }
            }
        }
        check("Ignore Obsidian configuration, hidden and unrelated files") {
            let scan = try VaultScan.inspect([".obsidian/a.md", ".git/a.md", "Notes/.temp.md", "~note.md", "photo.png"].map { VaultInput(path: $0, bytes: Data([0xff])) }, libraryID: library)
            try require(scan.managed.isEmpty && scan.proposedImports.isEmpty && scan.issues.isEmpty)
        }
        check("Duplicate note IDs quarantine every copy") {
            let data = try document().bytes
            let scan = try VaultScan.inspect(["one.md", "two.md", "three.md"].map { VaultInput(path: $0, bytes: data) }, libraryID: library)
            try require(scan.managed.isEmpty && scan.issues.count == 3)
        }
        check("Case-equivalent paths quarantine both copies") {
            let scan = try VaultScan.inspect([VaultInput(path: "Notes/A.md", bytes: Data("One".utf8)), VaultInput(path: "Notes/a.md", bytes: Data("Two".utf8))], libraryID: library)
            try require(scan.managed.isEmpty && scan.proposedImports.isEmpty && scan.issues.count == 2)
        }
        check("Wrong library, unavailable placeholders and symlinks are visible errors") {
            let data = try document().bytes
            let scan = try VaultScan.inspect([VaultInput(path: "link.md", bytes: data, isSymbolicLink: true), VaultInput(path: "offline.md", bytes: data, isDownloaded: false)], libraryID: library)
            try require(scan.issues.map(\.error) == [.symbolicLink, .unavailable])
            let other = try VaultScan.inspect([VaultInput(path: "note.md", bytes: data)], libraryID: UUID())
            try require(other.managed.isEmpty && other.issues.first?.error == .invalidIdentity)
        }
        check("Scan count and aggregate byte limits fail without partial plans") {
            try rejects { _ = try VaultScan.inspect(Array(repeating: VaultInput(path: "a.md", bytes: Data()), count: 10_001), libraryID: library) }
            let data = Data(repeating: 65, count: 2 * 1024 * 1024)
            try rejects { _ = try VaultScan.inspect((0..<51).map { VaultInput(path: "\($0).md", bytes: data) }, libraryID: library) }
        }
        check("Unchanged base yields no writes") {
            let doc = try document()
            try require(try plan(doc, state(doc), doc).action == .unchanged)
        }
        check("Jot-only title/body edit proposes vault write") {
            let doc = try document(); var local = try state(doc); local.body = "Jot edit"
            let result = try plan(doc, local, doc)
            try require(result.action == .writeVault && result.expectedLocalFingerprint == local.fingerprint)
            try require(result.expectedExternalHash == VaultDigest.bytes(doc.bytes))
        }
        check("External-only text, pin and Areas edits propose local update") {
            let base = try document(); var fields = base.fields
            fields.body = "Obsidian edit\n"; fields.title = ""; fields.pinned = true; fields.areas = ["Home"]
            let remote = try VaultDocument(base.updating(fields))
            try require(try plan(base, state(base), remote).action == .updateLocal)
        }
        check("Pin, Area and protected-state-only Jot edits count as changes") {
            let doc = try document()
            for dimension in 0..<3 {
                var local = try state(doc)
                if dimension == 0 { local.pinned = true }
                if dimension == 1 { local.areaIDs = ["home"] }
                if dimension == 2 { local.protectedState = "new-transcript" }
                try require(try plan(doc, local, doc).action == .writeVault)
            }
        }
        check("Concurrent differing edits retain all three alternatives") {
            let base = try document(), remote = try document(body: "Obsidian version\n")
            var local = try state(base); local.body = "Jot version\n"
            let result = try plan(base, local, remote)
            try require(result.action == .conflict)
            try require(result.local == local && result.base?.documentBytes == base.bytes && result.external?.document.bytes == remote.bytes)
        }
        check("Concurrent identical changes acknowledge without duplication") {
            let base = try document(), remote = try document(body: "Same change\n")
            try require(try plan(base, state(remote), remote).action == .acknowledge)
        }
        check("External unknown-property change retained without losing local edits") {
            let base = try document(extra: "custom: old\n"), remote = try document(extra: "custom: new\n")
            try require(try plan(base, state(base), remote).action == .acknowledge)
            var local = try state(base); local.body = "Local change\n"
            try require(try plan(base, local, remote).action == .conflict)
        }
        check("Rename/move keeps note ID and acknowledges path") {
            let doc = try document()
            let result = try plan(doc, state(doc), doc, path: "Moved/renamed.md")
            try require(result.action == .acknowledge && result.external?.document.noteID == note)
            try require(result.external?.path == "Moved/renamed.md")
        }
        check("No base, missing file or missing local note blocks without deletion") {
            let doc = try document()
            try require(try plan(doc, state(doc), doc, base: false).action == .blocked)
            try require(try plan(doc, state(doc), nil).action == .blocked)
            try require(try plan(doc, nil, doc).action == .blocked)
        }
        check("Conflict IDs are stable across replay and change with incoming bytes") {
            let base = try document(), remote = try document(body: "External\n")
            var local = try state(base); local.body = "Local\n"
            let a = try plan(base, local, remote), b = try plan(base, local, remote)
            let c = try plan(base, local, document(body: "External v2\n"))
            try require(a.proposalID == b.proposalID && a.proposalID != c.proposalID)
        }
        check("Area ordering does not create a local change") {
            let doc = try document(areas: "[Home, Work]"); var local = try state(doc); local.areaIDs.reverse()
            try require(try plan(doc, local, doc).action == .unchanged)
        }
        check("Unrelated external content cannot be paired with claimed local state") {
            let doc = try document(), remote = try document(body: "Other")
            let base = try VaultBase(libraryID: library, noteID: note, state: state(doc), path: "Notes/note.md", documentBytes: doc.bytes)
            let result = try VaultPlanner.plan(libraryID: library, noteID: note, base: base, local: state(doc), external: candidate(remote), externalState: state(doc), catalogue: catalogue)
            try require(result.action == .blocked)
        }
        check("Header without final newline accepts a new body without corrupting delimiter") {
            let doc = try VaultDocument(Data("---\ntitle: \"\"\n---".utf8))
            var fields = doc.fields; fields.body = "New body"
            let result = try VaultDocument(doc.updating(fields))
            try require(result.fields.body == "New body")
        }
        check("Explicit pin false and empty Areas reconcile as deliberate changes") {
            let initial = try document(areas: "[Work, Home]")
            var start = initial.fields; start.pinned = true
            let base = try VaultDocument(initial.updating(start))
            var end = start; end.areas = []; end.pinned = false
            let remote = try VaultDocument(base.updating(end))
            try require(try plan(base, state(base), remote).action == .updateLocal)
            try require(try state(remote).areaIDs.isEmpty && !remote.fields.pinned)
        }
        check("Unicode-equivalent filenames cannot claim independent documents") {
            let inputs = [VaultInput(path: "Café.md", bytes: Data("One".utf8)),
                          VaultInput(path: "Cafe\u{301}.md", bytes: Data("Two".utf8))]
            let scan = try VaultScan.inspect(inputs, libraryID: library)
            try require(scan.proposedImports.isEmpty && scan.issues.count == 2)
        }
        check("Planner blocks inconsistent Area claims and corrupt base identity") {
            let doc = try document(); var wrong = try state(doc); wrong.areaIDs = ["home"]
            let base = try VaultBase(libraryID: library, noteID: note, state: state(doc), path: "Notes/note.md", documentBytes: doc.bytes)
            let result = try VaultPlanner.plan(libraryID: library, noteID: note, base: base, local: state(doc), external: candidate(doc), externalState: wrong, catalogue: catalogue)
            try require(result.action == .blocked)
            var bad = base; bad.noteID = UUID()
            let other = try VaultPlanner.plan(libraryID: library, noteID: note, base: bad, local: state(doc), external: candidate(doc), externalState: state(doc), catalogue: catalogue)
            try require(other.action == .blocked)
            try rejects { _ = try VaultScan.state(candidate(doc), catalogue: catalogue + [VaultArea(id: "work", name: "Travel")], protectedState: "audio") }
        }
        check("Unicode codepoint edits are preserved even when visually equivalent") {
            let base = try document(title: "Café", body: "Café\n")
            var fields = base.fields; fields.title = "Cafe\u{301}"; fields.body = "Cafe\u{301}\n"
            let edited = try VaultDocument(base.updating(fields))
            try require(edited.fields.title.utf8.elementsEqual(fields.title.utf8))
            try require(edited.fields.body.utf8.elementsEqual(fields.body.utf8))
            try require(edited.bytes != base.bytes)
            var local = try state(base); local.body = fields.body
            try require(try plan(base, local, base).action == .writeVault)
        }
        check("Protected-reference changes on both sides remain a conflict") {
            let base = try document(), remote = try document(body: "External body change")
            var local = try state(base); local.protectedState = "new-saved-transcript"
            let result = try plan(base, local, remote)
            try require(result.action == .conflict && result.local?.protectedState == "new-saved-transcript")
        }
        check("Disposable file round-trip leaves originals and backup bytes untouched") {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let base = try document(), source = folder.appendingPathComponent("note.md"), backup = folder.appendingPathComponent("backup.md")
            try base.bytes.write(to: source); try base.bytes.write(to: backup)
            let loaded = try VaultDocument(Data(contentsOf: source)); var changed = loaded.fields; changed.body = "Edited in disposable folder\n"
            let proposed = try loaded.updating(changed)
            try require(try Data(contentsOf: source) == base.bytes)
            try proposed.write(to: source)
            let remote = try VaultDocument(Data(contentsOf: source))
            try require(try plan(base, state(base), remote).action == .updateLocal)
            try require(try Data(contentsOf: backup) == base.bytes)
        }
        print("RESULT: \(passed) passed, \(failed) failed")
        if failed > 0 { exit(1) }
        if CommandLine.arguments.count == 2 { try writeExample(to: URL(fileURLWithPath: CommandLine.arguments[1])) }
    }

    static func writeExample(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let base = try document(extra: "# Unknown properties survive\naliases: [Riverside]\n")
        var local = try state(base); local.body = "Jot: walk on Saturday.\n"
        var fields = base.fields; fields.body = "Obsidian: walk on Sunday.\n"
        let remote = try VaultDocument(base.updating(fields)), result = try plan(base, local, remote)
        for (name, bytes) in [("Base.md", base.bytes), ("Jot.md", try base.updating(VaultFields(title: local.title, body: local.body, areas: ["Work"], pinned: local.pinned))), ("Obsidian.md", remote.bytes)] {
            try bytes.write(to: directory.appendingPathComponent(name), options: .withoutOverwriting)
        }
        let summary = "# Actual foundation output\n\nSynthetic fixture; not a connected vault or UI screenshot.\n\n| Input | Body |\n| --- | --- |\n| Base | Walk by the river. |\n| Jot | Jot: walk on Saturday. |\n| Obsidian | Obsidian: walk on Sunday. |\n\n**Computed decision: \(result.action.rawValue).** All three inputs remain available.\n\nProposal ID: `\(result.proposalID)`\n\nUnknown properties and Markdown are retained in the accompanying files. These three files intentionally share an ID to show alternatives; do not import this folder as a real vault.\n"
        try Data(summary.utf8).write(to: directory.appendingPathComponent("README.md"), options: .withoutOverwriting)
    }
}

import Foundation
import Darwin

private struct Failure: Error { var message: String }

/// Persisted synthetic replica; one compare-and-save represents the required future
/// Core Data transaction. It does not establish actual Core Data/provider behaviour.
private final class Replica: VaultRecoveryReplica {
    struct Stored: Codable { var value: VaultEditVersion?; var applies = 0 }
    let url: URL
    var fail = false
    var failApply = false
    var beforeApply: (() throws -> Void)?
    init(_ url: URL, initial: VaultEditVersion? = nil) throws {
        self.url = url
        if !FileManager.default.fileExists(atPath: url.path) { try save(Stored(value: initial)) }
    }
    func stored() throws -> Stored { try JSONDecoder().decode(Stored.self, from: Data(contentsOf: url)) }
    func save(_ value: Stored) throws { try JSONEncoder().encode(value).write(to: url, options: .atomic) }
    func read(_ noteID: UUID) throws -> VaultEditVersion? {
        if fail { throw VaultRecoveryError.unavailable }
        let value = try stored().value
        guard value == nil || value?.noteID == noteID else { throw VaultRecoveryError.invalid }
        return value
    }
    func apply(_ version: VaultEditVersion, expectedContentID: String?) throws {
        try beforeApply?(); beforeApply = nil
        if fail || failApply { throw VaultRecoveryError.unavailable }
        var old = try stored()
        guard old.value?.contentID == expectedContentID else { throw VaultRecoveryError.stale }
        old.value = version; old.applies += 1; try save(old)
    }
}

@main
struct VaultRecoveryChecks {
    static let library = UUID(uuidString: "11111111-1111-4111-8111-111111111111")!
    static let vault = UUID(uuidString: "33333333-3333-4333-8333-333333333333")!
    static let note = UUID(uuidString: "22222222-2222-4222-8222-222222222222")!
    static func require(_ value: @autoclosure () throws -> Bool, _ message: String = "Check failed") throws {
        if try !value() { throw Failure(message: message) }
    }
    static func rejects(_ body: () throws -> Void) throws {
        do { try body() } catch { return }
        throw Failure(message: "Expected rejection")
    }
    static func version(_ body: String, time: Double, pinned: Bool = false, area: String = "work") throws -> VaultEditVersion {
        let fields = VaultFields(title: "River walk", body: body, areas: area == "work" ? ["Work"] : ["Home"], pinned: pinned)
        let raw = try VaultDocument(Data(body.utf8)).updating(fields, assigning: (note, library))
        return VaultEditVersion(noteID: note, state: VaultState(title: fields.title, body: body, areaIDs: [area], pinned: pinned, protectedState: ""), document: raw, areaNames: [area: area == "work" ? "Work" : "Home"], editedAt: time, timeKind: .sourceEdit)
    }
    static func temp() throws -> URL {
        let root = URL(fileURLWithPath: "/private/tmp/JotRecovery-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }
    static func journal(_ root: URL, quota: Int = 128 * 1024 * 1024, fault: (() throws -> Void)? = nil) throws -> VaultJournal {
        try VaultJournal(root: root.appendingPathComponent("journal"), libraryID: library, vaultID: vault, quota: quota, beforePublish: fault)
    }
    private static func setup(_ root: URL, localWins: Bool = false) throws -> (VaultJournal, Replica, Replica, String) {
        let j = try journal(root), old = try version("Jot: Saturday", time: localWins ? 300 : 100), new = try version("Obsidian: Sunday", time: 200)
        let l = try Replica(root.appendingPathComponent("local.json"), initial: old)
        let r = try Replica(root.appendingPathComponent("external.json"), initial: new)
        let id = try j.prepare(localID: j.record(old), externalID: j.record(new))
        return (j, l, r, id)
    }
    static func worker(root: URL, point: String) throws {
        let pieces = point.components(separatedBy: ":")
        let (j,l,r,id) = try setup(root, localWins: pieces[0] == "local")
        try Data(id.utf8).write(to: root.appendingPathComponent("operation.txt"))
        try j.recover(id, local: l, external: r) { stage in if stage == pieces[1] { _exit(75) } }
        _exit(76)
    }
    static func main() throws {
        if CommandLine.arguments.count == 4 && CommandLine.arguments[1] == "--crash" {
            try worker(root: URL(fileURLWithPath: CommandLine.arguments[2]), point: CommandLine.arguments[3]); return
        }
        var count = 0, failures = 0
        func test(_ name: String, _ body: () throws -> Void) {
            do { try body(); count += 1; print("PASS \(name)") }
            catch { failures += 1; print("FAIL \(name): \(error)") }
        }
        test("Newest edit wins in either location") {
            let a = try version("A", time: 100), b = try version("B", time: 200)
            try require(try VaultLatestEdit.winner([a,b]).id == b.id)
            try require(try VaultLatestEdit.winner([b,a]).id == b.id)
        }
        test("Tie breaks by stable whole-version hash, independent of editor order") {
            let a = try version("A", time: 200), b = try version("B", time: 200)
            let expected = a.contentID > b.contentID ? a.id : b.id
            try require(try VaultLatestEdit.winner([a,b]).id == expected)
            try require(try VaultLatestEdit.winner([b,a]).id == expected)
        }
        test("Pin and Areas alone participate in version ordering") {
            let a = try version("Same body", time: 100)
            for b in [try version("Same body", time: 200, pinned: true), try version("Same body", time: 200, area: "home")] {
                try require(a.contentID != b.contentID)
                try require(try VaultLatestEdit.winner([a,b]).id == b.id)
            }
        }
        test("Invalid clocks reject direct tokens and use persisted first-observed fallback") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let j = try journal(root), value = try version("No clock", time: 100)
            let id = try j.observe(noteID: note, state: value.state, document: value.document, areaNames: value.areaNames, sourceTime: .nan, observedAt: 300)
            try require(j.manifest.versions[id]?.editedAt == 300 && j.manifest.versions[id]?.timeKind == .firstObserved)
            let again = try j.observe(noteID: note, state: value.state, document: value.document, areaNames: value.areaNames, sourceTime: nil, observedAt: 900)
            try require(again == id)
            var invalid = value; invalid.editedAt = .infinity
            try rejects { _ = try j.record(invalid) }
        }
        test("Sync-created mtimes do not create new edits; explicit revert can") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let j = try journal(root), a = try version("Same bytes", time: 100)
            let id = try j.record(a)
            var copy = a; copy.editedAt = 900
            try require(try j.record(copy) == id && j.manifest.versions.count == 1)
            let event = try j.record(copy, explicitUserEdit: true)
            try require(event != id && j.manifest.versions.count == 2)
        }
        test("Delayed offline arrival preserves original edit time") {
            let a = try version("Earlier edit arrives late", time: 100), b = try version("Later edit", time: 200)
            try require(try VaultLatestEdit.winner([b,a]).state.body == "Later edit")
        }
        test("Clock skew uses documented recorded-time policy, not impossible true-time inference") {
            let skew = try version("Skewed future timestamp", time: 9_999), normal = try version("Normal timestamp", time: 200)
            try require(try VaultLatestEdit.winner([skew,normal]).id == skew.id)
        }
        test("Recovery converges automatically and retains losing bytes") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let (j,l,r,id) = try setup(root)
            try j.recover(id, local: l, external: r)
            try require(try l.stored().value?.contentID == r.stored().value?.contentID)
            try require(j.manifest.operations[id]?.stage == .acknowledged)
            try require(j.manifest.versions.values.contains { $0.state.body == "Jot: Saturday" })
            try require(j.manifest.versions.count == 2 && j.manifest.bases[note.uuidString] != nil)
            try require(try l.stored().applies == 1 && r.stored().applies == 0)
        }
        test("Retries do not apply the same update twice") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let (j,l,r,id) = try setup(root)
            try j.recover(id, local: l, external: r); try j.recover(id, local: l, external: r)
            try require(try l.stored().applies == 1)
        }
        for side in ["local", "external"] {
        for point in ["prepared", "afterLocalEffect", "localApplied", "afterFileEffect", "fileApplied", "acknowledged"] {
            test("Process termination and reopening, \(side) winner, after \(point)") {
                let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
                let child = Process(); child.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
                child.arguments = ["--crash",root.path,side + ":" + point]; try child.run(); child.waitUntilExit()
                try require(child.terminationStatus == 75)
                let j = try journal(root), l = try Replica(root.appendingPathComponent("local.json")), r = try Replica(root.appendingPathComponent("external.json"))
                let id = try String(contentsOf: root.appendingPathComponent("operation.txt"), encoding: .utf8)
                try j.recover(id, local: l, external: r)
                let expected = side == "local" ? "Jot: Saturday" : "Obsidian: Sunday"
                try require(try l.stored().value?.state.body == expected && r.stored().value?.state.body == expected)
                try require(j.manifest.operations[id]?.stage == .acknowledged && j.manifest.versions.count == 2)
                try require(try l.stored().applies + r.stored().applies == 1)
            }
        }
        }
        test("A newer local edit arriving after preparation is preserved and wins automatically") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let (j,l,r,id) = try setup(root); let newest = try version("Newer Jot edit", time: 300)
            try l.save(Replica.Stored(value: newest))
            let replacement = try j.recover(id, local: l, external: r)
            try require(replacement != id && j.manifest.operations[id]?.stage == .superseded)
            try require(try r.stored().value?.state.body == "Newer Jot edit")
            try require(j.manifest.versions.count == 3)
        }
        for point in ["replacementPrepared", "replanned"] {
            test("Restart follows the durable replacement after \(point)") {
                let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
                var j: VaultJournal?
                let id: String
                let l: Replica, r: Replica
                do {
                    let setup = try setup(root); j = setup.0; l = setup.1; r = setup.2; id = setup.3
                }
                try l.save(Replica.Stored(value: version("New durable winner", time: 400)))
                try rejects { try j!.recover(id, local:l, external:r) { stage in if stage == point { throw VaultRecoveryError.interrupted } } }
                j = nil
                let reopened = try journal(root)
                let final = try reopened.recover(id, local:l, external:r)
                try require(reopened.manifest.operations[final]?.stage == .acknowledged)
                try require(try r.stored().value?.state.body == "New durable winner")
            }
        }
        test("A CAS race replans instead of overwriting a newly saved note") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let (j,l,r,id) = try setup(root)
            l.beforeApply = { try l.save(Replica.Stored(value: version("Racing local edit", time: 400))) }
            try j.recover(id, local: l, external: r)
            try require(try r.stored().value?.state.body == "Racing local edit")
            try require(j.manifest.versions.count == 3)
        }
        test("External arrival between local and file work is reselected and retained") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let (j,l,r,id) = try setup(root); var injected = false
            try j.recover(id, local: l, external: r) { point in
                if point == "afterLocalEffect" && !injected { injected = true; try r.save(Replica.Stored(value: version("New external edit", time: 500))) }
            }
            try require(try l.stored().value?.state.body == "New external edit")
            try require(j.manifest.versions.count == 3)
        }
        test("Missing or unavailable replica is not deletion or a create instruction") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let (j,l,r,id) = try setup(root); r.fail = true
            try rejects { try j.recover(id, local: l, external: r) }
            try require(try l.stored().applies == 0)
            r.fail = false; try r.save(Replica.Stored(value: nil))
            try rejects { try j.recover(id, local: l, external: r) }
            try require(try l.stored().applies == 0)
        }
        test("Atomic fake-store failure leaves target pending and original intact") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let (j,l,r,id) = try setup(root); l.failApply = true
            try rejects { try j.recover(id, local: l, external: r) }
            l.failApply = false
            try require(try l.stored().value?.state.body == "Jot: Saturday")
            try require(j.manifest.operations[id]?.stage == .prepared)
        }
        test("Disconnect invalidates pending operations and generation") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let (j,l,r,id) = try setup(root); let generation = j.manifest.generation
            try j.disconnect(); try require(generation != j.manifest.generation)
            try rejects { try j.recover(id, local: l, external: r) }
            try require(try l.stored().applies == 0)
        }
        test("Disconnect during callback prevents subsequent file effect") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let (j,l,r,id) = try setup(root)
            try rejects { try j.recover(id, local: l, external: r) { point in if point == "afterLocalEffect" { try j.disconnect() } } }
            try require(try r.stored().applies == 0)
            try require(j.manifest.bases.isEmpty)
        }
        test("Stable note reservations survive journal reopen") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            var j: VaultJournal? = try journal(root)
            let id = try j!.reserveNoteID(importKey: "external-path-and-source-hash")
            j = nil
            let reopened = try journal(root)
            try require(try reopened.reserveNoteID(importKey: "external-path-and-source-hash") == id)
        }
        test("Approved new-note create retries use one ID and one insert") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let j = try journal(root), v = try version("New external note", time: 100)
            let id = try j.prepare(localID: nil, externalID: j.record(v), allowCreate: true)
            let l = try Replica(root.appendingPathComponent("local.json")), r = try Replica(root.appendingPathComponent("external.json"), initial: v)
            try j.recover(id, local: l, external: r); try j.recover(id, local: l, external: r)
            try require(try l.stored().applies == 1 && l.stored().value?.noteID == note)
        }
        test("A prepared target cannot override a newer version already retained in the journal") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let (j,l,r,id) = try setup(root)
            _ = try j.record(version("Newest durable input",time:600))
            try j.recover(id,local:l,external:r)
            try require(try l.stored().value?.state.body == "Newest durable input" && r.stored().value?.state.body == "Newest durable input")
        }
        for boundary in ["prepared","localApplied","fileApplied"] {
            test("Newly journaled winner at \(boundary) is selected before acknowledgement") {
                let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
                let (j,l,r,id) = try setup(root); var injected = false
                let final = try j.recover(id,local:l,external:r) { stage in
                    if stage == boundary && !injected {
                        injected = true; _ = try j.record(version("New retained winner",time:700))
                    }
                }
                try require(try l.stored().value?.state.body == "New retained winner" && r.stored().value?.state.body == "New retained winner")
                try require(j.manifest.operations[final]?.stage == .acknowledged)
            }
        }
        test("Reappearing older inputs do not create a replacement cycle") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let (j,l,r,_) = try setup(root)
            let original = try l.stored().value!
            _ = try j.record(version("Newest known",time:500))
            let first = try j.prepare(localID:j.record(original),externalID:j.record(r.stored().value!))
            try l.save(Replica.Stored(value:version("Transient version",time:150)))
            try rejects { try j.recover(first,local:l,external:r) { if $0 == "replanned" { throw VaultRecoveryError.interrupted } } }
            try l.save(Replica.Stored(value:original))
            let final = try j.recover(first,local:l,external:r)
            try require(j.manifest.operations[final]?.stage == .acknowledged)
            try require(try l.stored().value?.state.body == "Newest known")
        }
        test("Previously acknowledged old inputs are reconciled again without stale acknowledgement") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let (j,l,r,id) = try setup(root); let original = try l.stored().value!
            try j.recover(id,local:l,external:r)
            try l.save(Replica.Stored(value:original))
            let next = try j.prepare(localID:j.record(original),externalID:j.record(r.stored().value!))
            try require(next != id)
            try j.recover(next,local:l,external:r)
            try require(try l.stored().value?.state.body == "Obsidian: Sunday")
        }
        test("Same-time known-token reuse is deterministic even with different time provenance") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let j = try journal(root); let source = try version("Same version",time:100)
            var fallback = source; fallback.timeKind = .firstObserved
            _ = try j.record(source,explicitUserEdit:true); _ = try j.record(fallback,explicitUserEdit:true)
            let expected = try VaultLatestEdit.winner([source,fallback]).id
            try require(try j.record(source) == expected && j.record(fallback) == expected)
        }
        test("Journal validates persisted Area IDs against their source names") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let j = try journal(root); var v = try version("Area mismatch",time:100)
            v.areaNames = ["work":"Home"]
            try rejects { _ = try j.record(v) }
            try require(j.manifest.versions.isEmpty)
        }
        test("Previously observed newer input survives delayed older versions on both replicas") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let (j,l,r,_) = try setup(root)
            let newest = try version("Already observed newest",time:500)
            _ = try j.record(newest)
            let id = try j.prepare(localID:j.record(l.stored().value!),externalID:j.record(r.stored().value!))
            try j.recover(id,local:l,external:r)
            try require(try l.stored().value?.state.body == "Already observed newest" && r.stored().value?.state.body == "Already observed newest")
        }
        test("Different protected references remain retained without automatic replacement") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let j = try journal(root); let a = try version("A",time:100)
            var b = try version("B",time:200); b.state.protectedState = "different-asset"
            let aID = try j.record(a), bID = try j.record(b)
            try rejects { _ = try j.prepare(localID:aID,externalID:bID) }
            try require(j.manifest.versions.count == 2 && j.manifest.operations.isEmpty)
        }
        test("Unknown journal format is rejected even when the payload hash matches") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            var j:VaultJournal? = try journal(root); _ = try j!.record(version("Original",time:100)); j = nil
            let headURL = root.appendingPathComponent("journal/HEAD")
            var head = try JSONSerialization.jsonObject(with:Data(contentsOf:headURL)) as! [String:Any]
            let payloadURL = root.appendingPathComponent("journal/" + (head["file"] as! String))
            var payload = try JSONSerialization.jsonObject(with:Data(contentsOf:payloadURL)) as! [String:Any]
            payload["format"] = "future-format"
            let bytes = try JSONSerialization.data(withJSONObject:payload)
            try bytes.write(to:payloadURL); head["hash"] = VaultDigest.bytes(bytes)
            try JSONSerialization.data(withJSONObject:head).write(to:headURL)
            try rejects { _ = try journal(root) }
        }
        test("An interrupted initial publication is not silently reset on reopen") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            try rejects { _ = try journal(root,fault:{throw VaultRecoveryError.interrupted}) }
            try rejects { _ = try journal(root) }
        }
        test("Single writer lock prevents simultaneous journal instances") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let j = try journal(root)
            try rejects { _ = try journal(root) }
            try require(j.manifest.enabled)
        }
        test("Corrupt HEAD never resets or rolls back a committed journal") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            var j: VaultJournal? = try journal(root); _ = try j!.record(version("Retained",time: 100)); j = nil
            try Data("truncated".utf8).write(to: root.appendingPathComponent("journal/HEAD"))
            try rejects { _ = try journal(root) }
            try require(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("journal").path).contains { $0.hasPrefix("state-") })
        }
        test("Missing or corrupted snapshot is refused") {
            for missing in [false,true] {
                let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
                var j: VaultJournal? = try journal(root); _ = try j!.record(version("Retained",time: 100)); j = nil
                let head = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("journal/HEAD"))) as! [String:Any]
                let url = root.appendingPathComponent("journal/" + (head["file"] as! String))
                if missing { try FileManager.default.removeItem(at: url) } else { try Data("corrupt".utf8).write(to: url) }
                try rejects { _ = try journal(root) }
            }
        }
        test("Wrong library or vault identity is refused") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            var j: VaultJournal? = try journal(root); _ = try j!.record(version("Retained",time: 100)); j = nil
            try rejects { _ = try VaultJournal(root: root.appendingPathComponent("journal"), libraryID: UUID(), vaultID: vault) }
            try rejects { _ = try VaultJournal(root: root.appendingPathComponent("journal"), libraryID: library, vaultID: UUID()) }
        }
        test("Symlink root, HEAD and path escaping snapshot pointer are refused") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            let actual = root.appendingPathComponent("actual"); try FileManager.default.createDirectory(at: actual,withIntermediateDirectories:true)
            let link = root.appendingPathComponent("link"); try FileManager.default.createSymbolicLink(at:link,withDestinationURL:actual)
            try rejects { _ = try VaultJournal(root:link,libraryID:library,vaultID:vault) }
            var j: VaultJournal? = try journal(root); _ = try j!.record(version("Retained",time:100)); j = nil
            let head = root.appendingPathComponent("journal/HEAD")
            try FileManager.default.removeItem(at:head); try FileManager.default.createSymbolicLink(at:head,withDestinationURL:root.appendingPathComponent("outside"))
            try rejects { _ = try journal(root) }
            try FileManager.default.removeItem(at:head)
            try Data("{\"format\":\"jot.journal-head.v1\",\"file\":\"../outside\",\"hash\":\"x\"}".utf8).write(to:head)
            try rejects { _ = try journal(root) }
        }
        test("Quota failure never changes the committed HEAD") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            var j: VaultJournal? = try journal(root); _ = try j!.record(version("Retained",time:100)); j = nil
            let head = try Data(contentsOf:root.appendingPathComponent("journal/HEAD"))
            j = try journal(root,quota:1)
            try rejects { _ = try j!.record(version("Cannot publish",time:200)) }
            try require(try Data(contentsOf:root.appendingPathComponent("journal/HEAD")) == head)
            j = nil; let reopened = try journal(root); try require(reopened.manifest.versions.count == 1)
        }
        test("Injected journal write failure keeps committed data and requires reopen") {
            let root = try temp(); defer { try? FileManager.default.removeItem(at: root) }
            var j: VaultJournal? = try journal(root); _ = try j!.record(version("Retained",time:100)); j = nil
            let head = try Data(contentsOf:root.appendingPathComponent("journal/HEAD"))
            j = try journal(root,fault:{ throw VaultRecoveryError.interrupted })
            try rejects { _ = try j!.record(version("Unpublished",time:200)) }
            try rejects { try j!.active() }
            try require(try Data(contentsOf:root.appendingPathComponent("journal/HEAD")) == head)
            j = nil; let reopened = try journal(root); try require(reopened.manifest.versions.count == 1)
        }
        print("RESULT: \(count) passed, \(failures) failed")
        if failures > 0 { exit(1) }
    }
}

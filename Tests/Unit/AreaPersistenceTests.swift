import XCTest
@testable import MyBrainApp

@MainActor
final class AreaPersistenceTests: XCTestCase {
    private func location() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("MyBrainAreas-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        return root.appendingPathComponent("Library.sqlite")
    }

    func testLegacyImportPreservesOrderIDsAndIntentionalEmptyList() async throws {
        let url = try location()
        let repo = try await NoteRepository.open(at: url)
        let legacy = [
            AreaPreference(id: "custom-1", name: "Renamed Work", swatch: .coral),
            AreaPreference(id: "initial-mint", name: "Fitness", swatch: .mint)
        ]
        let imported = try await repo.areaPersistence.load(legacy: JSONEncoder().encode(legacy))
        XCTAssertEqual(imported.areas, legacy)
        try await repo.close()
        let reopened = try await NoteRepository.open(at: url)
        let restored = try await reopened.areaPersistence.load(legacy: Data([0xff]))
        XCTAssertEqual(restored.areas, legacy)
        try await reopened.close()

        let empty = try await NoteRepository.open(at: location())
        let importedEmpty = try await empty.areaPersistence.load(legacy: Data("[]".utf8))
        XCTAssertTrue(importedEmpty.areas.isEmpty)
        let same = try await empty.areaPersistence.load(legacy: nil)
        XCTAssertTrue(same.areas.isEmpty)
        try await empty.close()
    }

    func testUnreadablePreferencesAndFailedImportCanRetry() async throws {
        let gate = AreaFaultGate()
        let repo = try await NoteRepository.open(at: location(), beforeAreaCommit: { @Sendable in try gate.check() })
        do {
            _ = try await repo.areaPersistence.load(legacy: Data([0xff]))
            XCTFail("Unreadable preferences accepted")
        } catch AreaStoreError.unreadablePreferences {}
        gate.arm()
        do {
            _ = try await repo.areaPersistence.load(legacy: nil)
            XCTFail("Import commit should fail")
        } catch AreaStoreError.saveFailed {}
        let catalog = try await repo.areaPersistence.load(legacy: nil)
        XCTAssertEqual(catalog.areas, AreaPreference.defaults)
        try await repo.close()
    }

    func testAssignmentsRollbackRelaunchRenameAndDeletionKeepNoteIntact() async throws {
        let url = try location()
        let gate = AreaFaultGate()
        let repo = try await NoteRepository.open(at: url, beforeAreaCommit: { @Sendable in try gate.check() })
        let note = try await repo.save(id: UUID(), title: "Reference", content: "Café notes", expectedRevision: nil)
        let catalog = try await repo.areaPersistence.load(legacy: nil)
        let work = catalog.areas[0], fitness = catalog.areas[1]
        let assigned = try await repo.areaPersistence.assign(noteID: note.id, areaIDs: [work.id, fitness.id])
        XCTAssertEqual(assigned.memberships[note.id], [work.id, fitness.id])
        gate.arm()
        do {
            _ = try await repo.areaPersistence.assign(noteID: note.id, areaIDs: [])
            XCTFail("Commit should fail")
        } catch AreaStoreError.saveFailed {}
        do {
            _ = try await repo.areaPersistence.assign(noteID: note.id, areaIDs: ["missing"])
            XCTFail("Unknown area should fail")
        } catch AreaStoreError.invalidArea {}
        try await repo.close()

        let reopened = try await NoteRepository.open(at: url)
        let restored = try await reopened.areaPersistence.load(legacy: nil)
        XCTAssertEqual(restored.memberships[note.id], [work.id, fitness.id])
        let renamed = AreaPreference(id: work.id, name: "Projects", swatch: .coral)
        let edited = try await reopened.areaPersistence.save(renamed)
        XCTAssertEqual(edited.areas.first, renamed)
        XCTAssertEqual(edited.memberships[note.id], [work.id, fitness.id])
        let removed = try await reopened.areaPersistence.delete(id: work.id)
        XCTAssertEqual(removed.memberships[note.id], [fitness.id])
        let cleared = try await reopened.areaPersistence.assign(noteID: note.id, areaIDs: [])
        XCTAssertNil(cleared.memberships[note.id])
        let notes = try await reopened.notes()
        XCTAssertEqual(notes, [note])
        try await reopened.close()
    }
}

private final class AreaFaultGate: @unchecked Sendable {
    private let lock = NSLock()
    private var armed = false

    func arm() { lock.withLock { armed = true } }

    func check() throws {
        try lock.withLock {
            if armed {
                armed = false
                throw AreaStoreError.saveFailed
            }
        }
    }
}

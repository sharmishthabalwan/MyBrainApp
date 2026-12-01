import CoreData
import Foundation

struct AreaCatalog: Sendable {
    var areas: [AreaPreference] = []
    var memberships: [UUID: Set<String>] = [:]
}

enum AreaStoreError: LocalizedError {
    case unreadablePreferences, invalidArea, duplicateName, unavailable, saveFailed

    var errorDescription: String? {
        switch self {
        case .unreadablePreferences: "Existing Areas could not be read. Their settings are still saved."
        case .invalidArea: "An Area is missing or invalid. Reopen the picker and try again."
        case .duplicateName: "An Area with this name already exists."
        case .unavailable: "Areas could not be opened. Your notes are still available."
        case .saveFailed: "Could not save changes to Areas. Try again."
        }
    }
}

@MainActor
final class AreaPersistence {
    private let context: NSManagedObjectContext
    private let beforeCommit: (@Sendable () throws -> Void)?

    init(context: NSManagedObjectContext, beforeCommit: (@Sendable () throws -> Void)?) {
        self.context = context
        self.beforeCommit = beforeCommit
    }

    /// nil means no prior preference. An empty JSON array is an intentional empty catalog.
    func load(legacy: Data?) async throws -> AreaCatalog {
        try await write { context in
            let markers = try context.fetch(NSFetchRequest<NSManagedObject>(entityName: "AreaImportMarker"))
            guard markers.count <= 1 else { throw AreaStoreError.unavailable }
            if let marker = markers.first {
                guard marker.value(forKey: "key") as? String == "legacy-area-definitions-v1" else {
                    throw AreaStoreError.unavailable
                }
                return
            }
            let definitions: [AreaPreference]
            if let legacy {
                guard let decoded = try? JSONDecoder().decode([AreaPreference].self, from: legacy),
                      Set(decoded.map(\.id)).count == decoded.count,
                      decoded.allSatisfy({ !$0.id.isEmpty && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
                    throw AreaStoreError.unreadablePreferences
                }
                definitions = decoded
            } else {
                definitions = AreaPreference.defaults
            }
            for (position, area) in definitions.enumerated() {
                let row = NSEntityDescription.insertNewObject(forEntityName: "LocalArea", into: context)
                Self.populate(row, area: area, position: Int64(position))
            }
            let marker = NSEntityDescription.insertNewObject(forEntityName: "AreaImportMarker", into: context)
            marker.setValue("legacy-area-definitions-v1", forKey: "key")
        }
    }

    func save(_ area: AreaPreference) async throws -> AreaCatalog {
        try await write { context in
            let name = area.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !area.id.isEmpty, !name.isEmpty else { throw AreaStoreError.invalidArea }
            let rows = try context.fetch(NSFetchRequest<NSManagedObject>(entityName: "LocalArea"))
            guard !rows.contains(where: { row in
                row.value(forKey: "id") as? String != area.id &&
                    (row.value(forKey: "name") as? String)?.localizedCaseInsensitiveCompare(name) == .orderedSame
            }) else { throw AreaStoreError.duplicateName }
            if let row = rows.first(where: { $0.value(forKey: "id") as? String == area.id }) {
                row.setValue(name, forKey: "name")
                row.setValue(area.swatch.rawValue, forKey: "swatch")
            } else {
                let position = (rows.compactMap { ($0.value(forKey: "position") as? NSNumber)?.int64Value }.max() ?? -1) + 1
                let row = NSEntityDescription.insertNewObject(forEntityName: "LocalArea", into: context)
                Self.populate(row, area: AreaPreference(id: area.id, name: name, swatch: area.swatch), position: position)
            }
        }
    }

    func delete(id: String) async throws -> AreaCatalog {
        try await write { context in
            let area = try Self.find("LocalArea", id: id, context: context)
            // Delete rows explicitly so the pre-commit catalog also excludes them.
            for membership in area.value(forKey: "memberships") as? Set<NSManagedObject> ?? [] {
                context.delete(membership)
            }
            context.delete(area)
        }
    }

    func assign(noteID: UUID, areaIDs: Set<String>) async throws -> AreaCatalog {
        try await write { context in
            let note = try Self.find("StoredNote", id: noteID as NSUUID, context: context)
            guard !NoteRepository.isHidden(note) else { throw AreaStoreError.invalidArea }
            let existing = note.value(forKey: "areaMemberships") as? Set<NSManagedObject> ?? []
            var remaining = areaIDs
            for row in existing {
                guard let area = row.value(forKey: "area") as? NSManagedObject,
                      let id = area.value(forKey: "id") as? String else { throw AreaStoreError.unavailable }
                if remaining.remove(id) == nil { context.delete(row) }
            }
            for id in remaining {
                let area = try Self.find("LocalArea", id: id, context: context)
                let row = NSEntityDescription.insertNewObject(forEntityName: "AreaMembership", into: context)
                row.setValue("manual", forKey: "origin")
                row.setValue(note, forKey: "note")
                row.setValue(area, forKey: "area")
            }
        }
    }

    private func write(_ change: @escaping @Sendable (NSManagedObjectContext) throws -> Void) async throws -> AreaCatalog {
        let context = context
        let beforeCommit = beforeCommit
        return try await context.perform {
            do {
                try change(context)
                let catalog = try Self.snapshot(context)
                if context.hasChanges {
                    try beforeCommit?()
                    try context.save()
                }
                return catalog
            } catch {
                context.rollback()
                throw error as? AreaStoreError ?? .saveFailed
            }
        }
    }

    nonisolated private static func find(_ entity: String, id: CVarArg, context: NSManagedObjectContext) throws -> NSManagedObject {
        let request = NSFetchRequest<NSManagedObject>(entityName: entity)
        request.predicate = NSPredicate(format: "id == %@", id)
        request.fetchLimit = 2
        let rows = try context.fetch(request)
        guard rows.count == 1, let row = rows.first else { throw AreaStoreError.invalidArea }
        return row
    }

    nonisolated private static func populate(_ row: NSManagedObject, area: AreaPreference, position: Int64) {
        row.setValue(area.id, forKey: "id")
        row.setValue(area.name, forKey: "name")
        row.setValue(area.swatch.rawValue, forKey: "swatch")
        row.setValue(position, forKey: "position")
    }

    nonisolated private static func snapshot(_ context: NSManagedObjectContext) throws -> AreaCatalog {
        let request = NSFetchRequest<NSManagedObject>(entityName: "LocalArea")
        request.sortDescriptors = [NSSortDescriptor(key: "position", ascending: true), NSSortDescriptor(key: "id", ascending: true)]
        var catalog = AreaCatalog()
        var ids = Set<String>()
        for row in try context.fetch(request) where !row.isDeleted {
            guard let id = row.value(forKey: "id") as? String, !id.isEmpty, ids.insert(id).inserted,
                  let name = row.value(forKey: "name") as? String, !name.isEmpty,
                  let raw = row.value(forKey: "swatch") as? String, let swatch = AreaSwatch(rawValue: raw) else {
                throw AreaStoreError.unavailable
            }
            catalog.areas.append(AreaPreference(id: id, name: name, swatch: swatch))
        }
        for row in try context.fetch(NSFetchRequest<NSManagedObject>(entityName: "AreaMembership")) where !row.isDeleted {
            guard let note = row.value(forKey: "note") as? NSManagedObject,
                  let noteID = note.value(forKey: "id") as? UUID,
                  let area = row.value(forKey: "area") as? NSManagedObject,
                  let areaID = area.value(forKey: "id") as? String, ids.contains(areaID),
                  row.value(forKey: "origin") as? String == "manual",
                  !(catalog.memberships[noteID]?.contains(areaID) ?? false) else {
                throw AreaStoreError.unavailable
            }
            // Memberships of hidden notes are kept in the store but not listed.
            if !NoteRepository.isHidden(note) { catalog.memberships[noteID, default: []].insert(areaID) }
        }
        return catalog
    }
}

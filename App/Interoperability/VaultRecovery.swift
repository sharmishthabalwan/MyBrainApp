import Foundation

/// A persisted edit token. Neither sync arrival time nor replica location is a tiebreaker.
struct VaultEditVersion: Codable, Sendable {
    enum TimeKind: String, Codable, Sendable { case sourceEdit, firstObserved }
    var noteID: UUID
    var state: VaultState
    var document: Data
    var areaNames: [String: String]
    var editedAt: Double
    var timeKind: TimeKind

    var contentID: String {
        VaultDigest.value([state.fingerprint, VaultDigest.bytes(document)])
    }
    var id: String { VaultDigest.value(self) }

    func validate(libraryID: UUID) throws {
        guard Self.validTime(editedAt), state.areaIDs.count <= 10_000,
              Set(state.areaIDs).count == state.areaIDs.count else { throw VaultRecoveryError.invalid }
        let doc = try VaultDocument(document)
        guard doc.libraryID == libraryID, doc.noteID == noteID,
              doc.fields.title.utf8.elementsEqual(state.title.utf8),
              doc.fields.body.utf8.elementsEqual(state.body.utf8), doc.fields.pinned == state.pinned else { throw VaultRecoveryError.invalid }
        let decoded = try VaultScan.state(VaultCandidate(path: "note.md", document: doc),
            catalogue: areaNames.map { VaultArea(id: $0.key, name: $0.value) }, protectedState: state.protectedState)
        guard decoded.fingerprint == state.fingerprint else { throw VaultRecoveryError.invalid }
        // A production adapter must additionally validate the actual protected references.
    }
    static func validTime(_ time: Double) -> Bool {
        time.isFinite && (-62_135_596_800...253_402_300_799).contains(time)
    }
}

enum VaultRecoveryError: Error, Equatable {
    case invalid, corrupt, unsafePath, locked, quota, inactive, stale, unavailable, interrupted
    case unsupportedProtectedChange, needsReopen, retryLimit
}

enum VaultLatestEdit {
    static func winner(_ versions: [VaultEditVersion]) throws -> VaultEditVersion {
        guard let first = versions.first, versions.allSatisfy({ $0.noteID == first.noteID && VaultEditVersion.validTime($0.editedAt) }) else { throw VaultRecoveryError.invalid }
        return versions.max {
            if $0.editedAt != $1.editedAt { return $0.editedAt < $1.editedAt }
            if $0.contentID != $1.contentID { return $0.contentID < $1.contentID }
            return $0.id < $1.id
        }!
    }
}

struct VaultRecoveryOperation: Codable, Sendable {
    enum Stage: String, Codable { case prepared, localApplied, fileApplied, acknowledged, superseded }
    var id: String
    var noteID: UUID
    var generation: UUID
    var localID: String?
    var externalID: String?
    var targetID: String
    var attempt = 0
    var stage = Stage.prepared
    var replacementID: String? = nil
}

struct VaultRecoveryManifest: Codable, Sendable {
    var format = "jot.journal.v1"
    var libraryID: UUID
    var vaultID: UUID
    var generation = UUID()
    var enabled = true
    var versions: [String: VaultEditVersion] = [:]
    var operations: [String: VaultRecoveryOperation] = [:]
    var bases: [String: String] = [:]
    var reservedIDs: [String: UUID] = [:]
}

/// Fake-store/prototype boundary only. A production adapter must implement one atomic
/// compare-and-save of the entire local note state, not a series of UI save actions.
protocol VaultRecoveryReplica: AnyObject {
    func read(_ noteID: UUID) throws -> VaultEditVersion?
    func apply(_ version: VaultEditVersion, expectedContentID: String?) throws
}

extension VaultJournal {
    /// Known content defaults to its durable original token: re-observing a copied file
    /// with a new mtime cannot create a fresh edit. Explicit user commits can create a
    /// new edit event even when reverting to previously seen content.
    func record(_ value: VaultEditVersion, explicitUserEdit: Bool = false) throws -> String {
        try active()
        try value.validate(libraryID: manifest.libraryID)
        let known = manifest.versions.values.filter { $0.noteID == value.noteID && $0.contentID == value.contentID }
        if !explicitUserEdit, !known.isEmpty { return try VaultLatestEdit.winner(Array(known)).id }
        if manifest.versions[value.id] != nil { return value.id }
        var next = manifest; next.versions[value.id] = value
        try commit(next)
        return value.id
    }

    func observe(noteID: UUID, state: VaultState, document: Data, areaNames: [String: String], sourceTime: Double?, observedAt: Double,
                 explicitUserEdit: Bool = false) throws -> String {
        guard VaultEditVersion.validTime(observedAt) else { throw VaultRecoveryError.invalid }
        let knownTime = sourceTime.flatMap { VaultEditVersion.validTime($0) ? $0 : nil }
        return try record(VaultEditVersion(noteID: noteID, state: state, document: document, areaNames: areaNames,
                                          editedAt: knownTime ?? observedAt,
                                          timeKind: knownTime == nil ? .firstObserved : .sourceEdit), explicitUserEdit: explicitUserEdit)
    }

    /// Call before identity stamping or insertion of an approved new external note.
    func reserveNoteID(importKey: String) throws -> UUID {
        try active()
        guard !importKey.isEmpty, importKey.utf8.count <= 256 else { throw VaultRecoveryError.invalid }
        if let id = manifest.reservedIDs[importKey] { return id }
        var next = manifest; let id = UUID(); next.reservedIDs[importKey] = id
        try commit(next); return id
    }

    func prepare(localID: String?, externalID: String?, allowCreate: Bool = false) throws -> String {
        try active()
        let ids = [localID, externalID].compactMap { $0 }
        guard !ids.isEmpty, allowCreate || ids.count == 2 else { throw VaultRecoveryError.unavailable }
        let values = try ids.map { id -> VaultEditVersion in
            guard let value = manifest.versions[id] else { throw VaultRecoveryError.invalid }; return value
        }
        guard Set(values.map { $0.state.protectedState }).count == 1 else { throw VaultRecoveryError.unsupportedProtectedChange }
        // A delayed older provider version must not roll back a newer input already retained.
        let known = manifest.versions.values.filter { $0.noteID == values[0].noteID && $0.state.protectedState == values[0].state.protectedState }
        let target = try VaultLatestEdit.winner(Array(known))
        let key = [manifest.generation.uuidString, target.noteID.uuidString, localID ?? "absent", externalID ?? "absent", target.id]
        var attempt = 0
        var id = VaultDigest.value(key + [String(attempt)])
        while let existing = manifest.operations[id] {
            if existing.stage != .superseded && existing.stage != .acknowledged { return id }
            if existing.stage == .acknowledged && values.allSatisfy({ $0.contentID == target.contentID }) { return id }
            attempt += 1
            guard attempt <= 4096 else { throw VaultRecoveryError.quota }
            id = VaultDigest.value(key + [String(attempt)])
        }
        var next = manifest
        next.operations[id] = VaultRecoveryOperation(id: id, noteID: target.noteID, generation: next.generation,
                                                      localID: localID, externalID: externalID, targetID: target.id, attempt: attempt)
        try commit(next); return id
    }

    func disconnect() throws {
        try active(); var next = manifest; next.enabled = false; next.generation = UUID(); try commit(next)
    }

    /// Synchronous, single writer. Caller checkpoints inject termination after durable
    /// commits or side effects. A stale observation is retained and automatically replanned.
    @discardableResult
    func recover(_ operationID: String, local: any VaultRecoveryReplica, external: any VaultRecoveryReplica,
                 checkpoint: (String) throws -> Void = { _ in }) throws -> String {
        var currentID = operationID
        for _ in 0..<16 {
            try active()
            guard let op = manifest.operations[currentID], op.generation == manifest.generation,
                  let target = manifest.versions[op.targetID] else { throw VaultRecoveryError.inactive }
            if op.stage == .superseded {
                guard let replacement = op.replacementID else { throw VaultRecoveryError.corrupt }
                currentID = replacement; continue
            }
            if op.stage == .acknowledged { return currentID }
            let left = try local.read(op.noteID), right = try external.read(op.noteID)
            for value in [left, right].compactMap({ $0 }) { try value.validate(libraryID: manifest.libraryID) }
            func expected(_ value: VaultEditVersion?, _ oldID: String?) -> Bool {
                value?.contentID == oldID.flatMap { manifest.versions[$0]?.contentID } || value?.contentID == target.contentID
            }
            func latestKnownID() throws -> String {
                try VaultLatestEdit.winner(manifest.versions.values.filter {
                    $0.noteID == op.noteID && $0.state.protectedState == target.state.protectedState
                }).id
            }
            let newestID = try latestKnownID()
            if !expected(left, op.localID) || !expected(right, op.externalID) || newestID != target.id {
                // Missing data is never treated as an intentional create/delete during replay.
                guard let left, let right else { throw VaultRecoveryError.unavailable }
                let leftID = try record(left), rightID = try record(right)
                let replacement = try prepare(localID: leftID, externalID: rightID)
                try checkpoint("replacementPrepared")
                var next = manifest; next.operations[currentID]?.stage = .superseded
                next.operations[currentID]?.replacementID = replacement; try commit(next)
                currentID = replacement
                try checkpoint("replanned"); continue
            }
            try checkpoint("prepared")
            try active()
            if try latestKnownID() != target.id { continue }
            if left?.contentID != target.contentID {
                do { try local.apply(target, expectedContentID: left?.contentID) }
                catch VaultRecoveryError.stale { continue }
            }
            try checkpoint("afterLocalEffect")
            try active(); var next = manifest; next.operations[currentID]?.stage = .localApplied; try commit(next)
            try checkpoint("localApplied")
            try active()
            if try latestKnownID() != target.id { continue }
            // Check both again: a local edit during file work must be retained, not overwritten.
            if try local.read(op.noteID)?.contentID != target.contentID || external.read(op.noteID)?.contentID != right?.contentID { continue }
            if right?.contentID != target.contentID {
                do { try external.apply(target, expectedContentID: right?.contentID) }
                catch VaultRecoveryError.stale { continue }
            }
            try checkpoint("afterFileEffect")
            try active(); next = manifest; next.operations[currentID]?.stage = .fileApplied; try commit(next)
            try checkpoint("fileApplied")
            try active()
            if try latestKnownID() != target.id { continue }
            guard try local.read(op.noteID)?.contentID == target.contentID,
                  try external.read(op.noteID)?.contentID == target.contentID else { continue }
            next = manifest; next.bases[op.noteID.uuidString] = target.id
            next.operations[currentID]?.stage = .acknowledged; try commit(next)
            try checkpoint("acknowledged")
            return currentID
        }
        throw VaultRecoveryError.retryLimit
    }
}

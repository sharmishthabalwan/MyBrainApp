import Foundation

struct VaultArea: Equatable, Sendable {
    var id: String
    var name: String
}

struct VaultState: Equatable, Codable, Sendable {
    var title: String
    var body: String
    var areaIDs: [String]
    var pinned: Bool
    /// Computed by a future validated asset/transcript reader, not trusted from Markdown.
    var protectedState: String

    func canonical() -> Self {
        var copy = self; copy.areaIDs = Array(Set(areaIDs)).sorted(); return copy
    }
    var fingerprint: String { VaultDigest.value(canonical()) }
}

struct VaultInput: Sendable {
    var path: String
    var bytes: Data
    var isSymbolicLink = false
    var isDownloaded = true
}

struct VaultCandidate: Sendable {
    var path: String
    var document: VaultDocument
}

struct VaultIssue: Equatable, Sendable {
    var path: String
    var error: VaultError
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.path.utf8.elementsEqual(rhs.path.utf8) && lhs.error == rhs.error
    }
}

/// No directory access: a future scanner must supply trustworthy availability/link flags.
struct VaultScan: Sendable {
    var managed: [UUID: VaultCandidate] = [:]
    var proposedImports: [VaultCandidate] = []
    var issues: [VaultIssue] = []

    static func inspect(_ inputs: [VaultInput], libraryID: UUID) throws -> Self {
        guard inputs.count <= 10_000, inputs.reduce(0, { $0 + Int64($1.bytes.count) }) <= 100 * 1024 * 1024 else { throw VaultError.tooLarge }
        var result = Self(), paths = Set<String>(), duplicateIDs = Set<UUID>()
        for input in inputs.sorted(by: { $0.path < $1.path }) {
            do {
                let components = try safeComponents(input.path)
                if components.contains(where: { $0.hasPrefix(".") || $0.hasPrefix("~") }) || !input.path.lowercased().hasSuffix(".md") { continue }
                guard !input.isSymbolicLink else { throw VaultError.symbolicLink }
                guard input.isDownloaded else { throw VaultError.unavailable }
                let pathKey = input.path.precomposedStringWithCanonicalMapping.lowercased()
                guard paths.insert(pathKey).inserted else { throw VaultError.duplicatePath }
                let document = try VaultDocument(input.bytes)
                let candidate = VaultCandidate(path: input.path, document: document)
                if let id = document.noteID {
                    guard document.libraryID == libraryID else { throw VaultError.invalidIdentity }
                    if duplicateIDs.contains(id) { throw VaultError.duplicateIdentity }
                    if let previous = result.managed.removeValue(forKey: id) {
                        duplicateIDs.insert(id)
                        result.issues.append(VaultIssue(path: previous.path, error: .duplicateIdentity))
                        throw VaultError.duplicateIdentity
                    }
                    result.managed[id] = candidate
                } else { result.proposedImports.append(candidate) }
            } catch let error as VaultError { result.issues.append(VaultIssue(path: input.path, error: error)) }
        }
        // Case/Unicode-equivalent paths must quarantine both sides, not leave an apparent winner.
        let colliding = Dictionary(grouping: inputs, by: { $0.path.precomposedStringWithCanonicalMapping.lowercased() })
            .filter { $0.value.count > 1 }.keys
        for key in colliding {
            result.managed = result.managed.filter { $0.value.path.precomposedStringWithCanonicalMapping.lowercased() != key }
            result.proposedImports.removeAll { $0.path.precomposedStringWithCanonicalMapping.lowercased() == key }
            for input in inputs where input.path.precomposedStringWithCanonicalMapping.lowercased() == key {
                let issue = VaultIssue(path: input.path, error: .duplicatePath)
                if !result.issues.contains(issue) { result.issues.append(issue) }
            }
        }
        return result
    }

    static func safeComponents(_ path: String) throws -> [String] {
        let parts = path.components(separatedBy: "/")
        guard !path.contains(where: { $0 == "\\" || $0 == ":" || $0.isNewline || $0 == "\0" }),
              !path.hasPrefix("/"), parts.count <= 16,
              parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else { throw VaultError.unsafePath }
        return parts
    }

    static func state(_ candidate: VaultCandidate, catalogue: [VaultArea], protectedState: String) throws -> VaultState {
        guard catalogue.allSatisfy({ !$0.id.isEmpty && !areaKey($0.name).isEmpty }),
              Set(catalogue.map(\.id)).count == catalogue.count else { throw VaultError.invalidValue("catalogue") }
        var ids: [String] = []
        for name in candidate.document.fields.areas {
            let key = areaKey(name)
            let matches = catalogue.filter { areaKey($0.name) == key }
            guard !matches.isEmpty else { throw VaultError.unknownArea(name) }
            guard matches.count == 1, !matches[0].id.isEmpty else { throw VaultError.ambiguousArea(name) }
            ids.append(matches[0].id)
        }
        guard Set(ids).count == ids.count else { throw VaultError.invalidValue("areas") }
        let f = candidate.document.fields
        return VaultState(title: f.title, body: f.body, areaIDs: ids.sorted(), pinned: f.pinned, protectedState: protectedState)
    }

    private static func areaKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }
}

struct VaultBase: Sendable {
    var libraryID: UUID
    var noteID: UUID
    var state: VaultState
    var path: String
    var documentBytes: Data
}

struct VaultPlan: Sendable {
    enum Action: String, Codable, Sendable {
        case unchanged, writeVault, updateLocal, acknowledge, conflict, blocked
    }
    var action: Action
    var reason: String?
    var proposalID: String
    var expectedLocalFingerprint: String?
    var expectedExternalHash: String?
    // Retain the source alternatives for a future durable journal. No mutations happen here.
    var base: VaultBase?
    var local: VaultState?
    var external: VaultCandidate?
    var externalState: VaultState?
}

enum VaultPlanner {
    static func plan(libraryID: UUID, noteID: UUID, base: VaultBase?, local: VaultState?,
                     external: VaultCandidate?, externalState: VaultState?, catalogue: [VaultArea]) -> VaultPlan {
        var action = VaultPlan.Action.blocked, reason: String? = "A complete agreed base and both current versions are required."
        if let base, let local, let external, let externalState {
            do {
                _ = try VaultScan.safeComponents(external.path)
                _ = try VaultScan.safeComponents(base.path)
                let baseDocument = try VaultDocument(base.documentBytes)
                guard base.libraryID == libraryID, base.noteID == noteID,
                      baseDocument.noteID == noteID, baseDocument.libraryID == libraryID,
                      external.document.noteID == noteID, external.document.libraryID == libraryID else { throw VaultError.invalidIdentity }
                // Refuse accidentally pairing a current document with unrelated decoded state.
                let decodedExternal = try VaultScan.state(external, catalogue: catalogue, protectedState: externalState.protectedState)
                let decodedBase = try VaultScan.state(VaultCandidate(path: base.path, document: baseDocument), catalogue: catalogue, protectedState: base.state.protectedState)
                guard decodedExternal.fingerprint == externalState.fingerprint, decodedBase.fingerprint == base.state.fingerprint else { throw VaultError.invalidValue("state") }
                let localChanged = local.fingerprint != base.state.fingerprint
                let externalChanged = external.document.bytes != base.documentBytes || !external.path.utf8.elementsEqual(base.path.utf8) || externalState.fingerprint != base.state.fingerprint
                reason = nil
                if !localChanged && !externalChanged { action = .unchanged }
                else if local.fingerprint == externalState.fingerprint { action = .acknowledge }
                else if localChanged && !externalChanged { action = .writeVault }
                else if !localChanged && externalChanged { action = .updateLocal }
                else { action = .conflict }
            } catch { reason = "Identity, path or document state needs review." }
        }
        struct Identity: Codable {
            var library: UUID; var note: UUID; var action: VaultPlan.Action; var reason: String?
            var baseState: String?; var baseBytes: String?; var basePath: String?
            var local: String?; var external: String?; var path: String?; var externalState: String?
        }
        let id = Identity(library: libraryID, note: noteID, action: action, reason: reason,
                          baseState: base?.state.fingerprint, baseBytes: base.map { VaultDigest.bytes($0.documentBytes) }, basePath: base?.path,
                          local: local?.fingerprint, external: external.map { VaultDigest.bytes($0.document.bytes) },
                          path: external?.path, externalState: externalState?.fingerprint)
        return VaultPlan(action: action, reason: reason, proposalID: VaultDigest.value(id),
                         expectedLocalFingerprint: local?.fingerprint,
                         expectedExternalHash: external.map { VaultDigest.bytes($0.document.bytes) },
                         base: base, local: local, external: external, externalState: externalState)
    }
}

import Foundation
import SwiftUI

@MainActor
enum BackupPreferences {
    static func libraryID(scope: String, defaults: UserDefaults = .standard) throws -> UUID {
        let key = "backup.library-id.v1." + scope
        if let existing = defaults.object(forKey: key) {
            guard let string = existing as? String, let id = UUID(uuidString: string) else { throw BackupAccessError.invalidIdentity }
            return id
        }
        let id = UUID()
        defaults.set(id.uuidString, forKey: key)
        return id
    }
}

struct BackupExportReceipt: Codable {
    var date: Date
    var folderName: String
    var noteCount: Int
}
struct RecoveredLibrary: Identifiable, Sendable {
    var id: UUID
    var directory: URL
    var receipt: Receipt
    struct Receipt: Decodable, Sendable {
        var libraryID: UUID
        var snapshotID: UUID
        var restoredAt: Date
        var noteCount: Int?
    }
}

@MainActor
final class BackupModel: ObservableObject {
    @Published private(set) var busy = false
    @Published private(set) var progress = ""
    @Published private(set) var message: String?
    @Published private(set) var error: String?
    @Published private(set) var lastExport: BackupExportReceipt?
    @Published private(set) var recovered: [RecoveredLibrary] = []
    @Published private(set) var unavailableRecovered = 0
    let initialFolder: URL
    private let scope: String
    private let exporter: @MainActor (URL) async throws -> PortableLibrary
    private let files = BackupFolderTransfer()
    private let shelf: BackupShelf
    private let defaults: UserDefaults
    private var receiptKey: String { "backup.last-export.v1." + scope }

    init(scope: String, defaults: UserDefaults = .standard,
         locations: BackupShelf? = nil,
         exporter: @escaping @MainActor (URL) async throws -> PortableLibrary) {
        self.scope = scope
        self.defaults = defaults
        self.exporter = exporter
        shelf = locations ?? BackupShelf(scope: scope)
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Backups", isDirectory: true)
        initialFolder = scope == "library" ? base : base.appendingPathComponent("Review-" + String(scope.prefix(8)), isDirectory: true)
        lastExport = defaults.data(forKey: "backup.last-export.v1." + scope).flatMap { try? JSONDecoder().decode(BackupExportReceipt.self, from: $0) }
    }
    func load() async {
        do {
            try FileManager.default.createDirectory(at: initialFolder, withIntermediateDirectories: true)
            let result = try await shelf.list()
            recovered = result.items; unavailableRecovered = result.unavailable
        } catch { message = nil; self.error = "Recovered copies could not be listed. Close Backups and try again." }
    }
    func cancelled() {
        guard !busy else { return }
        error = nil
        message = "Folder selection cancelled."
    }

    func export(to folder: URL) async {
        guard !busy else { return }
        busy = true; error = nil; message = nil; progress = "Preparing backup…"
        defer { busy = false }
        do {
            let started = try BackupFolderAccess.begin(folder)
            defer { if started { folder.stopAccessingSecurityScopedResource() } }
            let work = try await shelf.work()
            defer { Task { await shelf.removeWork(work) } }
            let date = Date()
            let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd-HHmmss"
            let name = "Jot-Backup-" + formatter.string(from: date) + "-" + UUID().uuidString
            let local = work.appendingPathComponent(name, isDirectory: true)
            let library = try await exporter(local)
            progress = "Saving in Files…"
            _ = try await files.deliver(local, into: folder, name: name)
            let receipt = BackupExportReceipt(date: date, folderName: name, noteCount: library.notes.count)
            defaults.set(try JSONEncoder().encode(receipt), forKey: receiptKey)
            lastExport = receipt
            message = "Backup saved: \(library.notes.count) \(library.notes.count == 1 ? "note" : "notes"). If this folder is in iCloud, it may still be uploading."
        } catch { self.error = explanation(error, operation: "export") }
    }

    func restore(from folder: URL) async {
        guard !busy else { return }
        busy = true; error = nil; message = nil; progress = "Checking backup…"
        defer { busy = false }
        do {
            let started = try BackupFolderAccess.begin(folder)
            defer { if started { folder.stopAccessingSecurityScopedResource() } }
            let work = try await shelf.work()
            defer { Task { await shelf.removeWork(work) } }
            let incoming = try await files.receive(folder, into: work.appendingPathComponent("Incoming", isDirectory: true))
            progress = "Restoring a separate copy…"
            let destination = try await shelf.newDestination()
            let value = try await LocalBackup.restore(from: incoming, to: destination)
            let result = try await shelf.list()
            recovered = result.items; unavailableRecovered = result.unavailable
            message = "Recovered copy ready: \(value.notes.count) \(value.notes.count == 1 ? "note" : "notes"). Your current library is unchanged."
        } catch { self.error = explanation(error, operation: "restore") }
    }
    private func explanation(_ error: Error, operation: String) -> String {
        if let error = error as? PortableError { return error.localizedDescription }
        if let error = error as? BackupAccessError { return error.localizedDescription }
        if error is CancellationError { return "Operation cancelled. Your current library is unchanged." }
        return "Could not \(operation). Choose an available backup folder and try again. Your current library is unchanged."
    }
}

/// All recovered libraries are app-owned, persistent copies outside the active library.
actor BackupShelf {
    let root: URL
    private let fm = FileManager.default
    init(scope: String, root: URL? = nil) {
        self.root = root ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RecoveredLibraries", isDirectory: true).appendingPathComponent(scope, isDirectory: true)
    }
    func work() throws -> URL {
        let url = fm.temporaryDirectory.appendingPathComponent("JotBackupWork-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: url, withIntermediateDirectories: false)
        return url
    }
    func removeWork(_ url: URL) {
        guard url.lastPathComponent.hasPrefix("JotBackupWork-") else { return }
        try? fm.removeItem(at: url)
    }
    func newDestination() throws -> URL {
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        return root.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }
    func list() throws -> (items: [RecoveredLibrary], unavailable: Int) {
        guard fm.fileExists(atPath: root.path) else { return ([], 0) }
        var items = [RecoveredLibrary](), unavailable = 0
        for url in try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]) {
            guard let id = UUID(uuidString: url.lastPathComponent) else { continue }
            do {
                let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard values.isDirectory == true, values.isSymbolicLink != true else { throw PortableError.unsafePath }
                let file = url.appendingPathComponent("restore-source.json")
                let info = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
                guard info.isRegularFile == true, info.isSymbolicLink != true, (info.fileSize ?? Int.max) <= 16_384 else { throw PortableError.invalidSnapshot }
                let receipt = try JSONDecoder().decode(RecoveredLibrary.Receipt.self, from: Data(contentsOf: file))
                items.append(RecoveredLibrary(id: id, directory: url, receipt: receipt))
            } catch { unavailable += 1 }
        }
        return (items.sorted { $0.receipt.restoredAt > $1.receipt.restoredAt }, unavailable)
    }
}

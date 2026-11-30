import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Test screen: checks whether Jot can keep reading and writing a folder the owner picks once
/// (intended for the Obsidian vault in iCloud Drive). Not sync; nothing is imported.
@MainActor
final class ObsidianFolderCheckModel: ObservableObject {
    @Published private(set) var busy = false
    @Published private(set) var report: FolderCheckReport?
    @Published private(set) var folderChosen: Bool
    @Published var copied = false
    let launch = ObsidianFolderLaunchCheck.shared
    let pickerStart: URL?
    let scope: String
    private let store: FolderBookmarkStore
    private var previous: FolderListing?

    init(scope: String, defaults: UserDefaults = .standard, pickerStart: URL? = nil) {
        self.scope = scope
        store = FolderBookmarkStore(scope: scope, defaults: defaults)
        folderChosen = store.hasBookmark
        self.pickerStart = pickerStart ?? Self.uiTestFixture(scope: scope)
    }

    var recent: [FolderListing.Recent] { report?.listing?.recent() ?? [] }

    var summary: String {
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        return FolderCheckSummary.text(report: report, launch: launch.outcome, launchAt: launch.checkedAt,
                                       appVersion: version, system: "iOS " + UIDevice.current.systemVersion)
    }

    func chose(_ url: URL) async {
        guard !busy else { return }
        busy = true
        let store = store
        let saved: String? = await Task.detached(priority: .userInitiated) {
            do { try withFolderAccess(url) { _ in try store.save(url) }; return nil }
            catch { return folderCheckCode(error) }
        }.value
        busy = false
        if let saved {
            report = FolderCheckReport(checkedAt: Date(), folderChosen: false, access: .accessFailed(code: "bookmark could not be saved: " + saved))
            return
        }
        folderChosen = true
        previous = nil
        await check()
    }

    /// Lists the folder (metadata only). Writes the test file only when `write` is true,
    /// which happens only from the "Write test file" button.
    func check(write: Bool = false) async {
        guard !busy else { return }
        busy = true; copied = false
        defer { busy = false }
        let store = store
        let previous = previous
        let lastWrite = report?.testFile
        let next = await Task.detached(priority: .userInitiated) { () -> FolderCheckReport in
            let (access, url) = FolderAccessCheck.run(store)
            var report = FolderCheckReport(checkedAt: Date(), folderChosen: store.hasBookmark, access: access)
            guard access.passed, let url else { return report }
            withFolderAccess(url) { _ in
                do {
                    let listing = try FolderProbe.list(url)
                    report.listing = listing
                    if let previous { report.changes = FolderChanges(previous: previous, current: listing) }
                } catch { report.listError = folderCheckCode(error) }
                report.testFile = write ? FolderProbe.writeAndReadBack(url) : lastWrite
            }
            return report
        }.value
        report = next
        if let listing = next.listing { self.previous = listing }
    }

    func removeTestFile() async {
        guard !busy else { return }
        busy = true; copied = false
        defer { busy = false }
        let store = store
        let outcome = await Task.detached(priority: .userInitiated) { () -> (FolderAccessOutcome, Result<Bool, Error>?) in
            let (access, url) = FolderAccessCheck.run(store)
            guard access.passed, let url else { return (access, nil) }
            return (access, withFolderAccess(url) { _ in Result { try FolderProbe.removeTestFile(url) } })
        }.value
        var next = report ?? FolderCheckReport(checkedAt: Date(), folderChosen: store.hasBookmark, access: outcome.0)
        next.checkedAt = Date(); next.access = outcome.0
        switch outcome.1 {
        case .success(let removed)?: next.testFileRemoved = removed; next.testFile = nil
        case .failure(let error)?: next.testFile = TestFileResult(error: "remove failed: " + folderCheckCode(error)); next.testFileRemoved = nil
        case nil: break
        }
        report = next
    }

    func copySummary() {
        UIPasteboard.general.string = summary
        copied = true
    }

    /// UI tests only: a synthetic folder inside Jot's own Documents, so the Simulator test can pick it.
    private static func uiTestFixture(scope: String) -> URL? {
        #if DEBUG
        guard scope != "library", ProcessInfo.processInfo.arguments.contains("--folder-check-fixture") else { return nil }
        let fm = FileManager.default
        let folder = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FolderCheckFixture-" + String(scope.prefix(8)), isDirectory: true)
        let files = ["Welcome.md": "# Welcome\nSynthetic note.\n",
                     "Ideas/Garden.md": "Synthetic idea.\n",
                     "Ideas/.Remote.md.icloud": "placeholder",
                     "Readme.txt": "Not Markdown.\n",
                     ".obsidian/workspace.md": "Hidden settings, not a note.\n"]
        for (path, text) in files {
            let url = folder.appendingPathComponent(path)
            try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !fm.fileExists(atPath: url.path) { try? Data(text.utf8).write(to: url) }
        }
        return folder
        #else
        return nil
        #endif
    }
}

struct ObsidianFolderCheckView: View {
    @StateObject private var model: ObsidianFolderCheckModel
    @ObservedObject private var launch = ObsidianFolderLaunchCheck.shared
    @State private var picking = false

    init(scope: String) {
        _model = StateObject(wrappedValue: ObsidianFolderCheckModel(scope: scope))
    }

    var body: some View {
        Form {
            Section {
                Text("Test only. Jot checks whether it can keep reading and writing the folder you choose, such as your Obsidian vault in iCloud Drive. Nothing is imported or synced.")
                Text("Jot only lists files and writes one test file, \(FolderProbe.testFileName). It never changes or deletes any other file.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section {
                Text(FolderCheckSummary.describe(launch.outcome))
                    .accessibilityIdentifier("folderCheckLaunchStatus")
                if let at = launch.checkedAt {
                    Text(at, format: .dateTime.day().month().hour().minute().second())
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } header: { Text("First access since Jot opened") } footer: {
                Text("Jot opens the saved folder only when you open this screen, never at launch.")
            }
            Section {
                Button(model.folderChosen ? "Choose a different folder" : "Choose folder", systemImage: "folder") { picking = true }
                    .disabled(model.busy)
                    .accessibilityIdentifier("folderCheckChoose")
                Button("Check again", systemImage: "arrow.clockwise") { Task { await model.check() } }
                    .disabled(model.busy || !model.folderChosen)
                    .accessibilityIdentifier("folderCheckAgain")
                Button("Write test file", systemImage: "square.and.pencil") { Task { await model.check(write: true) } }
                    .disabled(model.busy || !model.folderChosen)
                    .accessibilityIdentifier("folderCheckWriteTest")
                Button("Remove test file", systemImage: "trash", role: .destructive) { Task { await model.removeTestFile() } }
                    .disabled(model.busy || !model.folderChosen)
                    .accessibilityIdentifier("folderCheckRemoveTestFile")
                if model.busy { ProgressView("Checking…") }
            } header: { Text("Folder") } footer: {
                Text("Opening this screen and Check again only read file details. Only Write test file writes, and only \(FolderProbe.testFileName).")
            }
            if let report = model.report {
                Section("Result") {
                    row("Access now", FolderCheckSummary.describe(report.access), id: "folderCheckAccess")
                    if let listing = report.listing {
                        row("Markdown files", "\(listing.markdownCount)", id: "folderCheckMarkdownCount")
                        row("Not yet downloaded", "\(listing.notDownloaded)", id: "folderCheckNotDownloaded")
                    } else if let error = report.listError {
                        row("List files", "FAIL (\(error))", id: "folderCheckListError")
                    }
                    if let changes = report.changes {
                        row("Since previous check", changes.text, id: "folderCheckChanges")
                    }
                    if let test = report.testFile {
                        row("Write test file", test.wrote ? "PASS" : "FAIL" + (test.error.map { " (\($0))" } ?? ""), id: "folderCheckWrite")
                        if test.wrote {
                            row("Read back", test.readBackMatches ? "PASS" : "FAIL" + (test.error.map { " (\($0))" } ?? ""), id: "folderCheckReadBack")
                        }
                    }
                    if let removed = report.testFileRemoved {
                        row("Remove test file", removed ? "PASS" : "nothing to remove", id: "folderCheckRemoved")
                    }
                }
                if !model.recent.isEmpty {
                    Section {
                        ForEach(model.recent, id: \.path) { file in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(file.path).lineLimit(2)
                                Text(file.modified, format: .dateTime.day().month().year().hour().minute().second())
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    } header: { Text("Five most recently modified") } footer: {
                        Text("Shown here only. File names are not included in the copied summary.")
                    }
                }
            }
            Section {
                Text(model.summary)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
                    .accessibilityIdentifier("folderCheckSummary")
                Button(model.copied ? "Copied" : "Copy results", systemImage: "doc.on.doc") { model.copySummary() }
                    .accessibilityIdentifier("folderCheckCopy")
            } header: { Text("Results to paste back") } footer: {
                Text("Counts and pass or fail lines only. No note text or file names except the test file.")
            }
        }
        .navigationTitle("Obsidian folder check")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await launch.runOnce(scope: model.scope)
            if model.folderChosen && model.report == nil { await model.check() }
        }
        .sheet(isPresented: $picking) {
            FolderCheckPicker(start: model.pickerStart) { url in
                picking = false
                Task { await model.chose(url) }
            } onCancel: { picking = false }
            .ignoresSafeArea()
        }
    }

    private func row(_ label: String, _ value: String, id: String) -> some View {
        LabeledContent(label) { Text(value).multilineTextAlignment(.trailing).accessibilityIdentifier(id) }
    }
}

private struct FolderCheckPicker: UIViewControllerRepresentable {
    var start: URL?
    var onSelect: (URL) -> Void
    var onCancel: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.allowsMultipleSelection = false
        if let start { picker.directoryURL = start }
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) { context.coordinator.parent = self }
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        var parent: FolderCheckPicker
        init(_ parent: FolderCheckPicker) { self.parent = parent }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { parent.onSelect(url) } else { parent.onCancel() }
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { parent.onCancel() }
    }
}

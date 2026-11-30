import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct BackupView: View {
    @ObservedObject var store: LibraryStore
    @StateObject private var model: BackupModel
    @State private var picker: BackupPickerPurpose?
    @State private var selectionReturned = false
    @Environment(\.dismiss) private var dismiss

    init(store: LibraryStore) {
        self.store = store
        _model = StateObject(wrappedValue: BackupModel(scope: store.preferenceScope, exporter: store.exportBackup))
    }
    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            Form {
                Section {
                    Text("Save a portable copy of your notes, Areas, pins, transcripts and original audio.")
                    Text("Only saved notes are included. Unsaved drafts and pending shared items are not backed up.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Export") {
                    Button("Export backup", systemImage: "square.and.arrow.up") { selectionReturned = false; picker = .export }
                        .disabled(model.busy || !store.isReady || !store.areasReady || store.isImporting)
                        .accessibilityIdentifier("exportBackupButton")
                    Text("Choose a folder in Files. Jot adds a new dated backup folder there.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if let receipt = model.lastExport {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Last successful export").font(.subheadline.bold())
                            Text(receipt.date, format: .dateTime.day().month().hour().minute())
                            Text("\(receipt.noteCount) \(receipt.noteCount == 1 ? "note" : "notes")")
                        }.accessibilityElement(children: .combine).accessibilityIdentifier("lastSuccessfulBackup")
                    }
                }
                Section("Restore") {
                    Button("Restore backup", systemImage: "arrow.counterclockwise") { selectionReturned = false; picker = .restore }
                        .disabled(model.busy)
                        .accessibilityIdentifier("restoreBackupButton")
                    Text("Select the dated backup folder. Jot creates a separate recovered copy for you to review. Your current library stays as it is.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if model.busy {
                    Section { ProgressView(model.progress).accessibilityIdentifier("backupProgress") }
                }
                if let error = model.error {
                    Section {
                        Text(error).accessibilityIdentifier("backupError")
                        Text("Choose the folder again to retry.").font(.footnote).foregroundStyle(.secondary)
                    }.id("backupResult")
                }
                if let message = model.message {
                    Section { Text(message).accessibilityIdentifier("backupStatus") }.id("backupResult")
                }
                Section {
                    NavigationLink {
                        ObsidianFolderCheckView(scope: store.preferenceScope)
                    } label: {
                        Label("Obsidian folder check", systemImage: "checklist")
                    }
                    .disabled(model.busy)
                    .accessibilityIdentifier("openObsidianFolderCheck")
                } header: { Text("Test") } footer: {
                    Text("Checks whether Jot can read and write your Obsidian folder. Nothing is synced.")
                }
                Section("Recovered copies on this iPhone") {
                    if model.unavailableRecovered > 0 {
                        Text("Some recovered copies could not be read. Their files have been kept.")
                            .font(.footnote).accessibilityIdentifier("unavailableRecoveredCopies")
                    }
                    if model.recovered.isEmpty {
                        Text("No recovered copies yet.").foregroundStyle(.secondary)
                    }
                    ForEach(model.recovered) { copy in
                        NavigationLink {
                            RecoveredLibraryView(copy: copy)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(copy.receipt.restoredAt, format: .dateTime.day().month().hour().minute())
                                if let count = copy.receipt.noteCount { Text("\(count) \(count == 1 ? "note" : "notes") · Read-only review").font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                        .disabled(model.busy)
                        .accessibilityIdentifier("recoveredLibrary-" + copy.id.uuidString)
                    }
                }
            }
            .onChange(of: model.message) { _, message in
                if message != nil { withAnimation { proxy.scrollTo("backupResult", anchor: .center) } }
            }
            .onChange(of: model.error) { _, error in
                if error != nil { withAnimation { proxy.scrollTo("backupResult", anchor: .center) } }
            }
            }
            .navigationTitle("Backups")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.body)
                            .frame(minWidth: 44, minHeight: 44)
                            .foregroundStyle(.primary)
                    }
                    .buttonStyle(.plain)
                    .disabled(model.busy)
                    .accessibilityLabel("Close Backups")
                    .accessibilityIdentifier("closeBackups")
                }
            }
            .interactiveDismissDisabled(model.busy)
            .task { await model.load() }
            .sheet(item: $picker, onDismiss: {
                if !selectionReturned { model.cancelled() }
            }) { purpose in
                BackupFolderPicker(initialFolder: model.initialFolder, purpose: purpose) { url in
                    selectionReturned = true
                    picker = nil
                    Task {
                        if purpose == .export { await model.export(to: url) }
                        else { await model.restore(from: url) }
                    }
                } onCancel: {
                    picker = nil
                    model.cancelled()
                }
                .id(purpose.id)
            }
        }
        .tint(Color(red: 0.72, green: 0.07, blue: 0.23))
    }
}

enum BackupPickerPurpose: String, Identifiable {
    case export, restore
    var id: String { rawValue }
}

struct BackupFolderPicker: UIViewControllerRepresentable {
    var initialFolder: URL
    var purpose: BackupPickerPurpose
    var onSelect: (URL) -> Void
    var onCancel: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.allowsMultipleSelection = false
        picker.isModalInPresentation = false
        picker.directoryURL = initialFolder
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) { context.coordinator.parent = self }
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        var parent: BackupFolderPicker
        init(_ parent: BackupFolderPicker) { self.parent = parent }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { parent.onSelect(url) } else { parent.onCancel() }
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { parent.onCancel() }
    }
}

private struct RecoveredLibraryView: View {
    let copy: RecoveredLibrary
    @State private var library: PortableLibrary?
    @State private var vault: AudioVault?
    @State private var error: String?
    var body: some View {
        Group {
            if let library {
                List {
                    Section {
                        Text("Read-only recovered copy. Your current library is unchanged.").font(.footnote)
                        Text("\(library.notes.count) \(library.notes.count == 1 ? "note" : "notes")")
                            .accessibilityIdentifier("recoveredNoteCount")
                    }
                    ForEach(Note.orderedForLibrary(library.notes, oldestFirst: false)) { note in
                        NavigationLink {
                            RecoveredNoteView(note: note, library: library, vault: vault)
                        } label: {
                            HStack(alignment: .top) {
                                if note.isPinned { Image(systemName: "pin.fill").accessibilityLabel("Pinned") }
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(note.displayTitle).lineLimit(3)
                                    if note.hasTitle { Text(note.previewText).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                                    let ids = Set(library.memberships.filter { $0.noteID == note.id }.map(\.areaID))
                                    AreaPills(areas: library.areas.filter { ids.contains($0.id) })
                                }
                            }
                        }.accessibilityIdentifier("recoveredNote-" + note.id.uuidString)
                    }
                }
            } else if let error {
                ContentUnavailableView {
                    Label("Could not open this copy", systemImage: "exclamationmark.triangle")
                } description: { Text(error) } actions: {
                    Button("Retry") { Task { await load() } }
                }
            } else { ProgressView("Opening recovered copy…") }
        }
        .navigationTitle("Recovered copy")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }
    private func load() async {
        error = nil
        do {
            let repository = try await NoteRepository.open(at: copy.directory.appendingPathComponent("Library.sqlite"))
            do {
                let value = try await repository.portablePersistence.snapshot(libraryID: copy.receipt.libraryID)
                let audio = repository.audioVault
                try await repository.close()
                guard !Task.isCancelled else { return }
                library = value; vault = audio
            } catch {
                try? await repository.close()
                throw error
            }
        } catch { self.error = "The recovered files could not be read. They have been kept, and your current library is unchanged." }
    }
}

private struct RecoveredNoteView: View {
    let note: Note
    let library: PortableLibrary
    let vault: AudioVault?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Read-only recovered note").font(.footnote).foregroundStyle(.secondary)
                if note.isPinned { Label("Pinned", systemImage: "pin.fill") }
                if note.hasTitle { Text(note.title).font(.largeTitle.bold()) }
                BackupReadOnlyBody(text: note.content)
                let ids = Set(library.memberships.filter { $0.noteID == note.id }.map(\.areaID))
                AreaPills(areas: library.areas.filter { ids.contains($0.id) })
                if let audio = note.audio, let vault {
                    AudioPlaybackView(duration: audio.duration) { try await vault.verifiedURL(audio) }
                }
                ForEach(library.transcripts.filter { $0.noteID == note.id && $0.hasSavedText }) { transcript in
                    Text("Saved transcript").font(.headline)
                    Text(transcript.text).textSelection(.enabled)
                }
            }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Recovered note")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct BackupReadOnlyBody: UIViewRepresentable {
    let text: String
    func makeUIView(context: Context) -> UITextView {
        let view = UITextView(usingTextLayoutManager: false)
        view.isEditable = false; view.isSelectable = true; view.isScrollEnabled = false
        view.backgroundColor = .clear; view.textContainerInset = .zero; view.textContainer.lineFragmentPadding = 0
        view.adjustsFontForContentSizeCategory = true
        view.accessibilityIdentifier = "recoveredNoteContent"
        return view
    }
    func updateUIView(_ view: UITextView, context: Context) {
        view.attributedText = InlineNoteBody.formatted(text, font: .preferredFont(forTextStyle: .body), includeLinks: true)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0 else { return nil }
        return CGSize(width: width, height: max(44, uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height))
    }
}

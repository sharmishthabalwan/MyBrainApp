import SwiftUI

/// Notes the person deleted. Nothing here is removed automatically; each note can be restored, or
/// deleted permanently after a confirmation, which also removes its saved audio original.
struct RecentlyDeletedView: View {
    @ObservedObject var store: LibraryStore
    @State private var loadError: String?

    var body: some View {
        List {
            Section {
                Text("Deleted notes stay here until you restore them or delete them permanently. Nothing is removed automatically.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let loadError {
                Section {
                    Text(loadError)
                    Button("Try again") { Task { await load() } }
                }
            }
            if store.deletedNotesLoaded && store.deletedNotes.isEmpty {
                Text("No recently deleted notes.").accessibilityIdentifier("recentlyDeletedEmpty")
            }
            ForEach(store.deletedNotes) { note in
                NavigationLink {
                    DeletedNoteView(store: store, noteID: note.id)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(note.displayTitle).font(.body.bold()).lineLimit(2)
                        if let deletedAt = note.deletedAt {
                            Text("Deleted " + deletedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("deletedNoteRow-" + note.id.uuidString)
            }
        }
        .navigationTitle("Recently deleted")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        do {
            try await store.loadDeletedNotes()
            loadError = nil
        } catch {
            loadError = "Recently deleted could not be opened. Your notes have not been changed."
        }
    }
}

/// Read-only view of a deleted note with Restore and Delete permanently.
struct DeletedNoteView: View {
    @ObservedObject var store: LibraryStore
    let noteID: UUID
    @State private var confirmingPermanent = false
    @State private var busy = false
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let note = store.deletedNotes.first(where: { $0.id == noteID }) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if note.hasTitle { Text(note.title).font(.title.bold()) }
                        if let audio = note.audio {
                            Label("Original audio · " + audio.durationLabel, systemImage: "waveform")
                        }
                        if !note.content.isEmpty {
                            Text(note.content).textSelection(.enabled).accessibilityIdentifier("deletedNoteContent")
                        }
                        if let error { Text(error).font(.footnote).accessibilityIdentifier("deletedNoteError") }
                        Button {
                            run { try await store.restoreDeleted(id: noteID) }
                        } label: {
                            Label("Restore", systemImage: "arrow.uturn.backward")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("restoreNoteButton")
                        Button(role: .destructive) {
                            confirmingPermanent = true
                        } label: {
                            Label("Delete permanently", systemImage: "trash")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("deletePermanentlyButton")
                    }
                    .disabled(busy)
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .alert("Delete permanently?", isPresented: $confirmingPermanent) {
                    Button("Delete permanently", role: .destructive) {
                        run { try await store.deletePermanently(id: noteID) }
                    }
                    .accessibilityIdentifier("confirmDeletePermanentlyButton")
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text(note.audio == nil
                         ? "This note will be removed from this iPhone. This cannot be undone."
                         : "This note and its saved audio original will be removed from this iPhone. This cannot be undone.")
                }
            } else {
                ContentUnavailableView("Note unavailable", systemImage: "trash")
            }
        }
        .navigationTitle("Deleted note")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func run(_ action: @escaping () async throws -> Void) {
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                try await action()
                dismiss()
            } catch NoteStoreError.audioCleanupFailed {
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

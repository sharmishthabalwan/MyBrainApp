import SwiftUI

/// Notes the person deleted. Everything in them is kept and nothing is removed automatically;
/// each note can be restored exactly as it was.
struct RecentlyDeletedView: View {
    @ObservedObject var store: LibraryStore
    @State private var loadError: String?
    @State private var restoreError: String?
    @State private var restoring: Set<UUID> = []

    var body: some View {
        List {
            Section {
                Text("Deleted notes stay here with their recordings, transcripts, Areas and media until you restore them. Nothing is removed automatically.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let loadError {
                Section {
                    Text(loadError)
                    Button("Try again") { Task { await load() } }
                }
            }
            if let restoreError {
                Text(restoreError).font(.footnote).accessibilityIdentifier("restoreNoteError")
            }
            if store.deletedNotesLoaded && store.deletedNotes.isEmpty {
                Text("No recently deleted notes.").accessibilityIdentifier("recentlyDeletedEmpty")
            }
            ForEach(store.deletedNotes) { note in
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { rowLink(note); restoreButton(note) }
                    VStack(alignment: .leading, spacing: 8) { rowLink(note); restoreButton(note) }
                }
            }
        }
        .navigationTitle("Recently deleted")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func rowLink(_ note: Note) -> some View {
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
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .accessibilityIdentifier("deletedNoteRow-" + note.id.uuidString)
    }

    private func restoreButton(_ note: Note) -> some View {
        Button("Restore") {
            restoring.insert(note.id)
            restoreError = nil
            Task {
                defer { restoring.remove(note.id) }
                do { try await store.restore(noteID: note.id) }
                catch { restoreError = "The note could not be restored. It is still here. Try again." }
            }
        }
        .buttonStyle(.bordered)
        .frame(minHeight: 44)
        .disabled(restoring.contains(note.id))
        .accessibilityLabel("Restore " + note.displayTitle)
        .accessibilityIdentifier("restoreRowButton-" + note.id.uuidString)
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

/// Read-only view of a deleted note with Restore.
struct DeletedNoteView: View {
    @ObservedObject var store: LibraryStore
    let noteID: UUID
    @State private var busy = false
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let note = store.deletedNotes.first(where: { $0.id == noteID }) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if note.hasTitle { Text(note.title).font(.title.bold()) }
                        ForEach(note.recordings) { audio in
                            Label("Recording · " + audio.durationLabel, systemImage: "waveform")
                        }
                        if !note.media.isEmpty {
                            Label("\(note.media.count) photo or video item\(note.media.count == 1 ? "" : "s")", systemImage: "photo")
                        }
                        if !note.content.isEmpty {
                            Text(note.content).textSelection(.enabled).accessibilityIdentifier("deletedNoteContent")
                        }
                        if let error { Text(error).font(.footnote).accessibilityIdentifier("deletedNoteError") }
                        Button {
                            busy = true
                            error = nil
                            Task {
                                defer { busy = false }
                                do { try await store.restore(noteID: noteID); dismiss() }
                                catch { self.error = "The note could not be restored. It is still here. Try again." }
                            }
                        } label: {
                            Label("Restore", systemImage: "arrow.uturn.backward")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(busy)
                        .accessibilityIdentifier("restoreNoteButton")
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                ContentUnavailableView("Note unavailable", systemImage: "trash")
            }
        }
        .navigationTitle("Deleted note")
        .navigationBarTitleDisplayMode(.inline)
    }
}

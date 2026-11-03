import SwiftUI

struct LibraryView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var store = LibraryStore()
    @State private var showingEditor = false
    @State private var query = ""
    @State private var recordingRoute: RecordingRoute?

    private var hasQuery: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var searchIsCurrent: Bool {
        store.completedQuery == query && store.completedSearchRevision == store.notesRevision
    }

    var body: some View {
        NavigationStack {
            Group {
                if !store.isReady {
                    if store.isLoading || store.loadError == nil {
                        ProgressView("Opening your library…")
                    } else {
                        ContentUnavailableView {
                            Label("Library unavailable", systemImage: "exclamationmark.triangle")
                        } description: {
                            Text(store.loadError ?? "Your library could not be opened.")
                        } actions: {
                            Button("Try again") { Task { await store.load() } }
                                .buttonStyle(.borderedProminent)
                                .accessibilityIdentifier("retryLoadButton")
                        }
                    }
                } else if hasQuery {
                    if !searchIsCurrent || store.isSearching {
                        ProgressView("Searching notes…")
                    } else if let message = store.searchError {
                        ContentUnavailableView {
                            Label("Search unavailable", systemImage: "exclamationmark.triangle")
                        } description: {
                            Text(message).accessibilityIdentifier("searchError")
                        } actions: {
                            Button("Try search again") { Task { await store.search(query) } }
                                .accessibilityIdentifier("retrySearchButton")
                            Button("Clear search") { query = "" }
                                .accessibilityIdentifier("clearSearchButton")
                        }
                    } else if store.searchResults.isEmpty {
                        ContentUnavailableView {
                            Label("No matching notes", systemImage: "magnifyingglass")
                        } description: {
                            Text("Try different words, or clear search to see all your notes.")
                        } actions: {
                            Button("Clear search") { query = "" }
                                .buttonStyle(.bordered)
                                .accessibilityIdentifier("clearSearchButton")
                        }
                    } else {
                        noteList(store.searchResults, searching: true)
                    }
                } else if store.notes.isEmpty {
                    ContentUnavailableView {
                        Label("Your thoughts start here", systemImage: "note.text")
                    } description: {
                        Text("Write or paste your first note. It stays with you offline.")
                    } actions: {
                        Button("New note") { showingEditor = true }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("firstNoteButton")
                    }
                } else {
                    noteList(store.notes, searching: false)
                }
            }
            .modifier(LibrarySearchField(query: $query))
            .navigationTitle("Library")
            .navigationDestination(for: UUID.self) { id in
                NoteDetailView(store: store, noteID: id)
            }
            .sheet(isPresented: $showingEditor) {
                NoteEditorView(onSave: store.save)
            }
            .sheet(item: $recordingRoute) { route in
                if let vault = store.audioVault { RecordingView(store: store, vault: vault, recovery: route.draft) }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                if let message = store.importError {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(message).font(.footnote).accessibilityIdentifier("shareImportError")
                        Button(store.isImporting ? "Importing…" : "Retry shared items") {
                            Task { await store.importShares() }
                        }
                        .disabled(store.isImporting)
                        .accessibilityIdentifier("retryShareImport")
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.regularMaterial)
                }
                if let error = store.audioRecoveryError {
                    Text(error).font(.footnote).padding(.horizontal).accessibilityIdentifier("audioRecoveryError")
                    Button("Retry recording recovery") { Task { await store.recoverRecordings() } }
                        .padding(.horizontal).frame(minHeight: 44)
                }
                if !store.recoveredRecordings.isEmpty {
                    Text("Unfinished recordings").font(.headline).padding(.horizontal)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(store.recoveredRecordings) { draft in
                                Button(draft.title.isEmpty ? "Review recording from " + draft.createdAt.formatted(date: .abbreviated, time: .shortened) : "Review " + draft.title) {
                                    recordingRoute = RecordingRoute(draft: draft)
                                }
                                .frame(minHeight: 44)
                                .accessibilityIdentifier("recoverRecording-\(draft.id.uuidString)")
                            }
                        }.padding(.horizontal)
                    }.frame(maxHeight: 180)
                }
                }.background(.regularMaterial)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { captureBar }
            .task { await store.load() }
            .task(id: SearchRequest(query: query, revision: store.notesRevision)) {
                if hasQuery {
                    // Coalesce typing without blocking input or saving; cancelled queries never publish.
                    do { try await Task.sleep(for: .milliseconds(150)) }
                    catch { return }
                }
                await store.search(query)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await store.importShares() } }
            }
        }
    }

    private var captureBar: some View {
        HStack(spacing: 4) {
            Button { showingEditor = true } label: {
                Text("Jot something down…")
                    .padding(.leading, 16)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("New note")
            .accessibilityHint("Opens a blank note ready for typing or pasting")
            .accessibilityIdentifier(hasQuery ? "searchNewNoteButton" : "newNoteButton")

            Button { recordingRoute = RecordingRoute(draft: nil) } label: {
                Image(systemName: "mic.fill")
                    .font(.title2)
                    .foregroundStyle(Color(white: 0.11))
                    .frame(width: 56, height: 56)
                    .background { Image("mic-orb").resizable().clipShape(Circle()) }
                    .shadow(color: .purple.opacity(0.18), radius: 8, y: 3)
            }
            .accessibilityLabel("Record voice note")
            .accessibilityIdentifier(hasQuery ? "searchRecordNoteButton" : "recordNoteButton")
        }
        .buttonStyle(.plain)
        .disabled(!store.isReady)
        .padding(4)
        .background(.regularMaterial, in: Capsule())
        .frame(maxWidth: 500)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private func noteList(_ notes: [Note], searching: Bool) -> some View {
        List {
            Section {
                ForEach(notes) { note in
                    NavigationLink(value: note.id) {
                        VStack(alignment: .leading, spacing: 8) {
                            if note.hasTitle {
                                Text(note.title)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text(note.previewText)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)
                            } else {
                                Text(note.previewText)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 4)
                            }
                            Text(note.createdAt, format: .dateTime.month(.abbreviated).day())
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 10)
                    }
                    .accessibilityLabel(note.accessibilitySummary)
                    .accessibilityValue(note.createdAt.formatted(date: .abbreviated, time: .omitted))
                    .accessibilityHint("Opens this note")
                    .accessibilityIdentifier("noteRow-\(note.id.uuidString)")
                }
            } header: {
                Text(searching ? "\(notes.count) \(notes.count == 1 ? "note" : "notes") found" : "A little space for your thoughts")
                    .textCase(nil)
                    .accessibilityIdentifier(searching ? "searchResultCount" : "libraryHeading")
            } footer: {
                Label("Saved on this iPhone", systemImage: "checkmark.circle")
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

private struct RecordingRoute: Identifiable {
    let id = UUID()
    let draft: AudioDraft?
}

private struct SearchRequest: Hashable {
    let query: String
    let revision: Int
}

struct NoteDetailView: View {
    @ObservedObject var store: LibraryStore
    let noteID: UUID
    @State private var showingEditor = false

    var body: some View {
        Group {
            if let note = store.notes.first(where: { $0.id == noteID }) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if note.hasTitle {
                            Text(note.title)
                                .font(.largeTitle.bold())
                                .accessibilityAddTraits(.isHeader)
                        }
                        Text(note.createdAt, format: .dateTime.day().month(.wide).year().hour().minute())
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let asset = note.audio, let vault = store.audioVault {
                            Label("Original audio · " + asset.durationLabel, systemImage: "waveform")
                            AudioPlaybackView(duration: asset.duration) { try await vault.verifiedURL(asset) }
                            if note.content.isEmpty { Text("Audio only. Transcription isn’t available yet.").font(.footnote) }
                        }
                        if !note.content.isEmpty {
                            NoteTextView(text: note.content)
                                .font(.body)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityIdentifier("noteContent")
                        }
                        Divider()
                        Label("Saved on this iPhone", systemImage: "checkmark.circle")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Edit") { showingEditor = true }
                            .accessibilityIdentifier("editNoteButton")
                    }
                }
                .sheet(isPresented: $showingEditor) {
                    NoteEditorView(note: note, onSave: store.save)
                }
            } else {
                ContentUnavailableView("Note unavailable", systemImage: "note.text")
            }
        }
        .navigationTitle("Note")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    LibraryView()
}

/// The system search bar clips text at the largest sizes on the tested OS.
/// Use a growing native text field there, retaining standard search elsewhere.
private struct LibrarySearchField: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size
    @Binding var query: String

    @ViewBuilder
    func body(content: Content) -> some View {
        if size.isAccessibilitySize {
            content.safeAreaInset(edge: .top) {
                HStack {
                    TextField("Search", text: $query)
                        .accessibilityLabel("Search notes")
                        .accessibilityIdentifier("accessibleSearchField")
                        .submitLabel(.search)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if !query.isEmpty {
                        Button("Clear", systemImage: "xmark.circle.fill") { query = "" }
                            .labelStyle(.iconOnly)
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityLabel("Clear search")
                    }
                }
                .padding()
                .background(.background)
            }
        } else {
            content.searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search notes")
        }
    }
}

import AVFoundation
import SwiftUI

struct LibraryView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject var store: LibraryStore
    @State private var showingEditor = false
    @State private var query = ""
    @State private var recordingRoute: RecordingRoute?
    @State private var path: [UUID] = []
    @ObservedObject private var recorder: RecordingController

    @State private var showingSearch = false
    @State private var showingFilters = false
    @State private var showingBackups = false
    @State private var typeFilter = HomeNoteType.all
    @AppStorage private var oldestFirst: Bool

    init(store: LibraryStore) {
        self.store = store
        _recorder = ObservedObject(wrappedValue: store.recorder)
        _oldestFirst = AppStorage(wrappedValue: false, "homeOldestEditedFirst.v1." + store.preferenceScope)
    }
    @State private var selectedAreas: Set<String> = []

    private var areas: [AreaPreference] { store.areaCatalog.areas }
    private var activeAreaIDs: Set<String> { selectedAreas.intersection(areas.map(\.id)) }
    private var filterCount: Int { (typeFilter == .all ? 0 : 1) + activeAreaIDs.count }

    private func visibleNotes(_ source: [Note]) -> [Note] {
        let areaIDs = activeAreaIDs
        let filtered = source.filter { note in
            (typeFilter == .all || typeFilter.matches(note)) &&
                (areaIDs.isEmpty || !areaIDs.isDisjoint(with: store.areaCatalog.memberships[note.id, default: []]))
        }
        return Note.orderedForLibrary(filtered, oldestFirst: oldestFirst)
    }

    private var hasQuery: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var searchIsCurrent: Bool {
        store.completedQuery == query && store.completedSearchRevision == store.notesRevision
    }

    var body: some View {
        NavigationStack(path: $path) {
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
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .top, spacing: 0) {
                if store.isReady { filterControls }
            }
            .modifier(LibrarySearchField(query: $query, showingSearch: $showingSearch))
            .navigationTitle("Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Image("home-ellipse").accessibilityHidden(true)
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text("All").font(.title3.bold())
                        Text("\(store.notes.count) \(store.notes.count == 1 ? "note" : "notes")")
                            .font(.caption).foregroundStyle(.secondary)
                    }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        RecentlyDeletedView(store: store)
                    } label: {
                        Image(systemName: "trash").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Recently deleted")
                    .accessibilityIdentifier("openRecentlyDeleted")
                    .disabled(!store.isReady)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingBackups = true } label: {
                        Image(systemName: "externaldrive").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Backups")
                    .accessibilityIdentifier("openBackups")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingSearch.toggle(); if !showingSearch { query = "" } } label: {
                        Image("home-search").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Search notes")
                    .accessibilityIdentifier("openLibrarySearch")
                }
            }
            .sheet(isPresented: $showingFilters) { filterSheet }
            .sheet(isPresented: $showingBackups) { BackupView(store: store) }
            .onChange(of: areas.map(\.id)) { _, ids in
                selectedAreas.formIntersection(ids)
            }
            .navigationDestination(for: UUID.self) { id in
                NoteDetailView(store: store, noteID: id)
            }
            .sheet(isPresented: $showingEditor) {
                NoteEditorView(onSave: store.save)
            }
            .sheet(item: $recordingRoute) { route in
                RecordingView(store: store, recovery: route.draft)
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
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 8) {
                    // One card at a time, above the capture bar, so it never covers the record control.
                    if let notice = store.notices.first, !recorder.isActive {
                        NoticeCard(notice: notice, perform: { handle($0, from: notice) },
                                   dismiss: { store.dismissNotice(notice.id) })
                            .id(notice.id) // each card is its own view, so its appearance is recorded
                            .onAppear { store.noticeDidAppear(notice.id) }
                            .padding(.horizontal, 16)
                            .frame(maxWidth: 500)
                            .transition(.opacity)
                    }
                    if let notice = recorder.notice {
                        HStack(alignment: .top, spacing: 8) {
                            Text(notice).font(.footnote).multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityIdentifier("recordingNotice")
                            Button { recorder.notice = nil } label: {
                                Image(systemName: "xmark").font(.footnote.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 44, height: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, -10).padding(.trailing, -8)
                            .accessibilityLabel("Dismiss message")
                            .accessibilityIdentifier("dismissRecordingNotice")
                        }
                        .padding(12)
                        .jotGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(.horizontal, 16)
                        .frame(maxWidth: 500)
                        .transition(.opacity)
                    }
                    if !recorder.isActive { captureBar }
                }
            }
            // After the bottom bars, so the background runs under them and the glass shows it.
            .background {
                GeometryReader { geometry in
                    Image("BrowsingBackground").resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                }.ignoresSafeArea().accessibilityHidden(true)
            }
            .task(id: SearchRequest(query: query, revision: store.notesRevision)) {
                if hasQuery {
                    // Coalesce typing without blocking input or saving; cancelled queries never publish.
                    do { try await Task.sleep(for: .milliseconds(150)) }
                    catch { return }
                }
                await store.search(query)
            }
        }
        // Above the navigation stack, so the panel stays in view if a note is opened mid-recording.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if recorder.isActive {
                RecordingPanel(controller: recorder)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.25), value: recorder.isActive)
        .animation(.easeInOut(duration: 0.25), value: recorder.notice)
        .animation(.easeInOut(duration: 0.25), value: store.notices)
    }

    private func handle(_ action: JotNotice.Action, from notice: JotNotice) {
        switch action {
        case .openNote(let id):
            store.dismissNotice(notice.id)
            path = [id]
        case .reviewRecording(let id):
            if let draft = store.recoveredRecordings.first(where: { $0.id == id }) ?? store.recoveredRecordings.first {
                recordingRoute = RecordingRoute(draft: draft)
            }
        case .retryRecovery:
            store.dismissNotice(notice.id)
            Task { await store.recoverRecordings() }
        }
    }

    private var captureBar: some View {
        HStack(spacing: 4) {
            Button { showingEditor = true } label: {
                Text("Jot something down…")
                    .foregroundStyle(.secondary)
                    .padding(.leading, 16)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("New note")
            .accessibilityHint("Opens a blank note ready for typing or pasting")
            .accessibilityIdentifier(hasQuery ? "searchNewNoteButton" : "newNoteButton")

            Button { Task { await recorder.start() } } label: {
                Image("home-mic")
                    .foregroundStyle(Color(white: 0.11))
                    .frame(width: 56, height: 56)
                    .background { Image("CaptureOrb").resizable().clipShape(Circle()) }
                    .shadow(color: .purple.opacity(0.18), radius: 8, y: 3)
            }
            .accessibilityLabel("Record voice note")
            .accessibilityHint("Starts recording right away")
            .accessibilityIdentifier(hasQuery ? "searchRecordNoteButton" : "recordNoteButton")
        }
        .buttonStyle(.plain)
        .disabled(!store.isReady)
        .padding(4)
        .jotGlass(in: Capsule())
        .frame(maxWidth: 500)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private var filterControls: some View {
        HStack {
            Button { showingFilters = true } label: {
                HStack(spacing: 6) {
                    Image("home-sliders")
                    Text(filterCount == 0 ? "Filter" : "Filter · \(filterCount)")
                }.modifier(HomeChipStyle(selected: filterCount > 0))
            }
            .accessibilityIdentifier("homeFilter")
            Spacer()
            Button { showingFilters = true } label: {
                HStack(spacing: 6) {
                    Image("home-sort")
                    Text(oldestFirst ? "Oldest first" : "Latest first")
                    Image("home-chevron")
                }.modifier(HomeChipStyle(selected: false))
            }
            .accessibilityLabel(oldestFirst ? "Oldest first" : "Latest first")
            .accessibilityIdentifier("homeSort")
        }
        .font(.subheadline)
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
    }

    private var filterSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("Filter & sort").font(.headline)
                    Spacer()
                    Button("Reset") { typeFilter = .all; selectedAreas = []; oldestFirst = false }
                }
                Text("Type").font(.caption.bold()).textCase(.uppercase)
                LazyVGrid(columns: [.init(.adaptive(minimum: 97))], alignment: .leading, spacing: 4) {
                    ForEach(HomeNoteType.allCases, id: \.self) { type in
                        Button { typeFilter = type } label: {
                            Text(type.rawValue).modifier(HomeChipStyle(selected: typeFilter == type))
                        }
                    }
                }
                Text("Area · pick one or more").font(.caption.bold())
                LazyVGrid(columns: [.init(.adaptive(minimum: 97))], alignment: .leading, spacing: 4) {
                    Button { selectedAreas = [] } label: {
                        Text("Any").modifier(HomeChipStyle(selected: activeAreaIDs.isEmpty))
                    }
                    ForEach(areas, id: \.id) { area in
                        Button {
                            if selectedAreas.contains(area.id) { selectedAreas.remove(area.id) }
                            else { selectedAreas.insert(area.id) }
                        } label: {
                            Text(area.name).modifier(HomeChipStyle(selected: selectedAreas.contains(area.id)))
                        }
                    }
                }
                Text("Sort").font(.caption.bold()).textCase(.uppercase)
                ForEach([false, true], id: \.self) { oldest in
                    Button { oldestFirst = oldest } label: {
                        HStack {
                            Text(oldest ? "Oldest first" : "Latest first")
                            Spacer()
                            Image(systemName: oldestFirst == oldest ? "checkmark.circle.fill" : "circle")
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }
                }
            }
            .padding(20)
            .buttonStyle(.plain)
        }
        .safeAreaInset(edge: .bottom) {
            let count = visibleNotes(hasQuery ? store.searchResults : store.notes).count
            Button { showingFilters = false } label: {
                Text("Show \(count) \(count == 1 ? "note" : "notes")").bold()
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.87, green: 0.12, blue: 0.31))
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .background(.regularMaterial)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func noteList(_ source: [Note], searching: Bool) -> some View {
        let notes = visibleNotes(source)
        return ScrollView {
            if searching {
                Text("\(notes.count) \(notes.count == 1 ? "note" : "notes") found")
                    .font(.caption).accessibilityIdentifier("searchResultCount")
            }
            if notes.isEmpty {
                ContentUnavailableView {
                    Label("No notes match these filters", systemImage: "line.3.horizontal.decrease")
                } actions: {
                    Button("Clear filters") { selectedAreas = []; typeFilter = .all }
                }
            } else {
                VStack(spacing: 18) {
                    let pinned = notes.filter(\.isPinned)
                    let others = notes.filter { !$0.isPinned }
                    if !pinned.isEmpty {
                        HomeNoteGrid(notes: pinned, vault: store.audioVault, areas: store.areaCatalog)
                    }
                    if !others.isEmpty {
                        HomeNoteGrid(notes: others, vault: store.audioVault, areas: store.areaCatalog)
                    }
                }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }

}

private struct HomeChipStyle: ViewModifier {
    let selected: Bool

    func body(content: Content) -> some View {
        content
            .font(.subheadline)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(selected ? Color(white: 0.11) : Color.primary.opacity(0.07), in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}

private enum HomeNoteType: String, CaseIterable {
    case all = "All", text = "Text", voice = "Voice", image = "Image", link = "Link", containsLink = "Contains a link"

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    func matches(_ note: Note) -> Bool {
        switch self {
        case .all: return true
        case .text: return note.audio == nil && !Self.link.matches(note)
        case .voice: return note.audio != nil
        case .image: return false // The current store has no image capture type.
        case .link:
            if !note.sourceURLs.isEmpty { return true }
            let value = note.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let url = URL(string: value), url.host != nil, !value.contains(where: \.isWhitespace) else { return false }
            return ["https", "http"].contains(url.scheme?.lowercased() ?? "")
        case .containsLink:
            let range = NSRange(note.content.startIndex..., in: note.content)
            return Self.detector?.matches(in: note.content, range: range).contains {
                ["https", "http"].contains($0.url?.scheme?.lowercased() ?? "")
            } == true
        }
    }
}

/// Two independent columns let short cards advance without leaving empty grid cells.
struct HomeNoteGrid: View {
    let notes: [Note]
    let vault: AudioVault?
    let areas: AreaCatalog
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var player = AudioPlaybackModel()
    @State private var playingID: UUID?

    private var columnCount: Int { typeSize.isAccessibilitySize ? 1 : 2 }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(0..<columnCount, id: \.self) { column in
                LazyVStack(spacing: 12) {
                    ForEach(Array(stride(from: column, to: notes.count, by: columnCount)), id: \.self) { index in
                        card(notes[index])
                    }
                }.frame(maxWidth: .infinity)
            }
        }
        .onDisappear { player.stop() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { player.stop() } }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in player.stop() }
    }

    private func card(_ note: Note) -> some View {
        let ids = areas.memberships[note.id, default: []]
        let names = areas.areas.filter { ids.contains($0.id) }.map(\.name)
        let areaLabel = names.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 8) {
            if let audio = note.audio, let vault {
                Button {
                    if playingID != note.id { player.stop() }
                    playingID = note.id
                    Task { await player.toggle { try await vault.verifiedURL(audio) } }
                } label: {
                    HStack(spacing: 9) {
                        Group {
                            if player.isPlaying && playingID == note.id {
                                Image(systemName: "pause.fill").foregroundStyle(.white)
                            } else {
                                Image("home-play")
                            }
                        }
                        .frame(width: 32, height: 32)
                        .background(Color(red: 0.95, green: 0.24, blue: 0.40), in: Circle())
                        Image(systemName: "waveform").font(.title2).foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 44)
                }
                .disabled(player.isLoading)
                .accessibilityLabel(player.isPlaying && playingID == note.id ? "Pause recording" : "Play recording")
                if let error = player.error, playingID == note.id {
                    Text(error).font(.caption)
                }
            }
            NavigationLink(value: note.id) {
                VStack(alignment: .leading, spacing: 10) {
                    if let audio = note.audio { Text(audio.durationLabel + " · Voice note").font(.caption).foregroundStyle(.secondary) }
                    if note.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption)
                            .accessibilityLabel("Pinned")
                            .accessibilityIdentifier("pinnedNote-" + note.id.uuidString)
                    }
                    if note.hasTitle { Text(note.title).font(.subheadline.bold()) }
                    if note.audio == nil || !note.content.isEmpty {
                        Text(note.previewText)
                            .font(.subheadline)
                            .lineSpacing(2)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 6)
                    }
                    if !ids.isEmpty {
                        AreaPills(areas: areas.areas.filter { ids.contains($0.id) })
                    }
                    Text(note.updatedAt.formatted(.relative(presentation: .named)))
                        .font(.caption2).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(note.accessibilitySummary)
            .accessibilityValue([note.isPinned ? "Pinned" : "", areaLabel, note.updatedAt.formatted(date: .abbreviated, time: .omitted)].filter { !$0.isEmpty }.joined(separator: ", "))
            .accessibilityHint("Opens this note")
            .accessibilityIdentifier("noteRow-\(note.id.uuidString)")
        }
        .buttonStyle(.plain)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.systemBackground).opacity(0.75), in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct RecordingRoute: Identifiable {
    let id = UUID()
    let draft: AudioDraft
}

private struct SearchRequest: Hashable {
    let query: String
    let revision: Int
}

#Preview {
    @Previewable @StateObject var store = LibraryStore()
    LibraryView(store: store).task { await store.load() }
}

/// The system search bar clips text at the largest sizes on the tested OS.
/// Use a growing native text field there, retaining standard search elsewhere.
private struct LibrarySearchField: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size
    @Binding var query: String

    @Binding var showingSearch: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if !showingSearch {
            content
        } else if size.isAccessibilitySize {
            content.safeAreaInset(edge: .top) {
                HStack {
                    TextField("Search notes", text: $query)
                        .accessibilityLabel("Search notes")
                        .accessibilityIdentifier("accessibleSearchField")
                        .submitLabel(.search)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Done") { query = ""; showingSearch = false }
                }.padding().background(.regularMaterial)
            }
        } else {
            content.searchable(text: $query, isPresented: $showingSearch,
                               placement: .navigationBarDrawer(displayMode: .always), prompt: "Search notes")
        }
    }
}

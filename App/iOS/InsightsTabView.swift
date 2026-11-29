import SwiftUI

/// A connection the reader can verify directly in the two original notes.
private struct LinkConnection: Identifiable {
    let first: Note
    let second: Note
    let link: URL

    var id: String {
        [first.id.uuidString, second.id.uuidString].sorted().joined(separator: "/")
    }

    // Pair successive notes for each link. A frequently shared URL should not
    // produce every possible combination or drown out the rest of the deck.
    static func find(in notes: [Note]) async -> [LinkConnection] {
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        var previous: [String: Note] = [:]
        var pairs = Set<String>()
        var result = [LinkConnection]()
        for note in notes {
            guard !Task.isCancelled else { return [] }
            var urls = Set(note.sourceURLs)
            let range = NSRange(note.content.startIndex..., in: note.content)
            detector?.enumerateMatches(in: note.content, range: range) { match, _, stop in
                if Task.isCancelled { stop.pointee = true }
                if let url = match?.url { urls.insert(url.absoluteString) }
            }
            for raw in urls.sorted() {
                guard let url = URL(string: raw), let scheme = url.scheme?.lowercased(),
                      ["http", "https"].contains(scheme), url.host != nil else { continue }
                if let moreRecent = previous[raw] {
                    let pair = LinkConnection(first: moreRecent, second: note, link: url)
                    if pairs.insert(pair.id).inserted { result.append(pair) }
                }
                previous[raw] = note
            }
        }
        return result
    }
}

private struct InsightReview: Codable {
    let pair: String
    let useful: Bool
    let date: Date
}

struct InsightsTabView: View {
    @ObservedObject var store: LibraryStore
    @AppStorage private var savedReviews: Data
    @State private var connections: [LinkConnection] = []
    @State private var indexedRevision: Int?
    @State private var showingInfo = false
    @GestureState private var drag: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    init(store: LibraryStore) {
        self.store = store
        _savedReviews = AppStorage(wrappedValue: Data(), "insights.link-feedback.v1." + store.preferenceScope)
    }

    private var reviews: [InsightReview] {
        (try? JSONDecoder().decode([InsightReview].self, from: savedReviews)) ?? []
    }

    private func record(_ reviews: [InsightReview]) {
        if let data = try? JSONEncoder().encode(reviews) { savedReviews = data }
    }

    var body: some View {
        let history = reviews
        let seen = Set(history.map(\.pair))
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let today = history.filter { Calendar.current.isDate($0.date, inSameDayAs: timeline.date) }
            let deck = Array(connections.lazy.filter { !seen.contains($0.id) }.prefix(max(0, 15 - today.count)))
            ScrollView {
                VStack(spacing: 18) {
                    header(count: deck.count)
                    if !store.isReady, let error = store.loadError {
                        Text(error)
                        Button("Try again") { Task { await store.load() } }
                    } else if !store.isReady || indexedRevision != store.notesRevision {
                        ProgressView("Checking your notes…").padding()
                    } else if let card = deck.first {
                        connectionCard(card, count: deck.count) { useful in
                            record(history + [InsightReview(pair: card.id, useful: useful, date: .now)])
                        }
                    } else {
                        VStack(spacing: 12) {
                            Text("You’re caught up").font(.title2.bold())
                                .accessibilityIdentifier("insightsCaughtUp")
                            Text("Come back tomorrow").font(.subheadline)
                            Text("\(today.count) reviewed today · \(today.filter(\.useful).count) useful")
                                .font(.footnote)
                        }
                        .multilineTextAlignment(.center)
                        .padding(28)
                        .frame(maxWidth: .infinity, minHeight: 190)
                        .background(.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 16))
                    }
                    if !today.isEmpty {
                        Button("Undo last swipe", systemImage: "arrow.uturn.backward") {
                            record(Array(history.dropLast()))
                        }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("insightsUndo")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
        }
        .background {
            GeometryReader { geometry in
                Image("BrowsingBackground").resizable().scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height).clipped()
            }.ignoresSafeArea()
        }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: store.notesRevision) {
            let revision = store.notesRevision
            let found = await LinkConnection.find(in: store.notes)
            guard !Task.isCancelled else { return }
            connections = found
            indexedRevision = revision
        }
        .alert("About Insights", isPresented: $showingInfo) {
            Button("Done", role: .cancel) {}
        } message: {
            Text("Two notes that contain the same web link can appear together here. Swipe right for useful or left for not useful. Your feedback stays on this device.")
        }
    }

    private func header(count: Int) -> some View {
        HStack {
            Circle().fill(.black.opacity(0.07)).frame(width: 40, height: 40)
                .accessibilityHidden(true)
            Spacer()
            VStack(spacing: 2) {
                Text("Insights").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Text("\(count) to review").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button { showingInfo = true } label: {
                Image(systemName: "info.circle").frame(width: 44, height: 44)
            }
            .background(.black.opacity(0.07), in: Circle())
            .foregroundStyle(.primary)
            .accessibilityLabel("About insights")
        }
        .padding(.top, 8)
    }

    private func connectionCard(_ card: LinkConnection, count: Int, swipe: @escaping (Bool) -> Void) -> some View {
        VStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Image("insight-link").accessibilityHidden(true)
                    Text("CONNECTION").font(.caption.bold())
                }
                .foregroundStyle(.tint)
                Text("These notes share a link").font(.title3.bold())
                Text(card.link.host ?? card.link.absoluteString)
                    .font(.subheadline).foregroundStyle(.secondary)
                ForEach([card.first, card.second]) { note in
                    NavigationLink {
                        NoteDetailView(store: store, noteID: note.id)
                            .toolbar(.visible, for: .navigationBar)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(note.createdAt, format: .dateTime.month(.abbreviated).day().year())
                                .font(.caption).foregroundStyle(.secondary)
                            if note.hasTitle { Text(note.title).font(.headline) }
                            Text(note.previewText).font(.subheadline)
                                .lineLimit(typeSize.isAccessibilitySize ? nil : 4)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12).background(.black.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the source note")
                    .accessibilityIdentifier("insightSource-\(note.id.uuidString)")
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 16))
            .rotationEffect(.degrees(reduceMotion ? 0 : Double(drag / 40)))
            .offset(x: reduceMotion ? 0 : drag * 0.35)
            .background {
                ForEach(0..<min(2, count - 1), id: \.self) { layer in
                    RoundedRectangle(cornerRadius: 16).fill(.white.opacity(0.52))
                        .padding(.horizontal, CGFloat(layer + 1) * 8)
                        .offset(y: CGFloat(layer + 1) * 7)
                        .zIndex(-Double(layer))
                }
            }
            .simultaneousGesture(DragGesture(minimumDistance: 18)
                .updating($drag) { value, offset, _ in
                    if abs(value.translation.width) > abs(value.translation.height) { offset = value.translation.width }
                }
                .onEnded { value in
                    let x = value.translation.width
                    if abs(x) > 60 && abs(x) > abs(value.translation.height) { swipe(x > 0) }
                })
            HStack {
                Button("Not useful") { swipe(false) }.accessibilityIdentifier("insightsNotUseful")
                Spacer()
                Button("Useful") { swipe(true) }.accessibilityIdentifier("insightsUseful")
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .padding(.top, CGFloat(min(2, count - 1)) * 7)
        }
    }
}

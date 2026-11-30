import SwiftUI

enum AreaSwatch: String, Codable, CaseIterable, Identifiable, Sendable {
    case lavender, mint, peach, lemon, sky, pink, lime, mauve, coral

    var id: Self { self }
    var color: Color {
        let rgb: UInt32
        switch self {
        case .lavender: rgb = 0xE3D7F5
        case .mint: rgb = 0xCDEFE0
        case .peach: rgb = 0xFDE2CF
        case .lemon: rgb = 0xF3F0B8
        case .sky: rgb = 0xD5E3F7
        case .pink: rgb = 0xFBD5E3
        case .lime: rgb = 0xDCEFB4
        case .mauve: rgb = 0xEBC9E8
        case .coral: rgb = 0xFBCFC4
        }
        return Color(red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
                     blue: Double(rgb & 255) / 255)
    }
}

struct AreaPreference: Codable, Identifiable, Hashable, Sendable {
    let id: String
    var name: String
    var swatch: AreaSwatch

    static func storageKey(scope: String) -> String { "localAreaDefinitions.v1." + scope }

    static var defaults: [Self] {
        let names = ["Work", "Fitness", "Meal planning", "Shopping", "Philosophy", "Motivation"]
        return zip(names, AreaSwatch.allCases).map { name, swatch in
            Self(id: "initial-" + swatch.rawValue, name: name, swatch: swatch)
        }
    }
}

private enum AreaDestination: Hashable { case area(String), unsorted, recentlyDeleted }

struct AreasTabView: View {
    @ObservedObject var store: LibraryStore
    @State private var path = NavigationPath()
    @State private var expanded: AreaPreference?
    @State private var editing: AreaPreference?
    @State private var deletion: AreaPreference?
    @State private var actionError: String?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var areas: [AreaPreference] { store.areaCatalog.areas }
    private var unsorted: [Note] { store.notes.filter { store.areaCatalog.memberships[$0.id, default: []].isEmpty } }

    private func notes(in areaID: String) -> [Note] {
        store.notes.filter { store.areaCatalog.memberships[$0.id, default: []].contains(areaID) }
    }

    private func countLabel(_ count: Int) -> String {
        "\(count) \(count == 1 ? "note" : "notes")"
    }

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { page in
                ScrollView {
                    VStack(spacing: 16) {
                        header
                        if let error = store.areasError {
                            Text(error).font(.footnote)
                            Button("Retry Areas") { Task { await store.loadAreas() } }
                                .disabled(store.areasBusy)
                        }
                        HStack(spacing: 10) {
                            Image(systemName: "sparkles").accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("AI sorting").font(.subheadline.bold())
                                Text("Automatic filing is unavailable.").font(.footnote)
                            }
                            Spacer()
                        }
                        .padding(14)
                        .background(.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 16))

                        ZStack {
                            cluster(width: page.size.width - 32)
                                .opacity(expanded == nil ? 1 : 0.2)
                                .accessibilityHidden(expanded != nil)
                                .allowsHitTesting(expanded == nil)
                            if let expanded {
                                Color.clear.contentShape(Rectangle())
                                    .onTapGesture { select(nil) }.accessibilityHidden(true)
                                detail(expanded)
                                    .transition(reduceMotion ? .opacity : .scale.combined(with: .opacity))
                            }
                        }
                        .frame(minHeight: max(280, page.size.height - 188))

                        NavigationLink(value: AreaDestination.recentlyDeleted) {
                            HStack(spacing: 10) {
                                Image(systemName: "trash").accessibilityHidden(true)
                                Text("Recently deleted").font(.subheadline.bold())
                                Spacer()
                                if store.deletedNotesLoaded { Text("\(store.deletedNotes.count)").font(.caption) }
                                Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                            }
                            .padding(14)
                            .frame(minHeight: 44)
                            .background(.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 16))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Recently deleted")
                        .accessibilityValue(store.deletedNotesLoaded ? countLabel(store.deletedNotes.count) : "")
                        .accessibilityIdentifier("recentlyDeletedButton")
                        .disabled(!store.isReady)
                        .task(id: store.isReady) { if store.isReady { try? await store.loadDeletedNotes() } }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
            }
            .background { background }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AreaDestination.self) { destination in
                switch destination {
                case .area(let id): areaNotes(notes(in: id), title: areas.first(where: { $0.id == id })?.name ?? "Area")
                case .unsorted: areaNotes(unsorted, title: "Unsorted")
                case .recentlyDeleted: RecentlyDeletedView(store: store)
                }
            }
            .navigationDestination(for: UUID.self) { id in NoteDetailView(store: store, noteID: id) }
        }
        .sheet(item: $editing) { area in
            AreaEditor(area: area, existing: areas) { changed in
                try await store.saveArea(changed)
                if expanded?.id == changed.id { expanded = changed }
            }
        }
        .alert("Delete this area?", isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }),
               presenting: deletion) { area in
            Button("Delete area", role: .destructive) {
                Task {
                    do {
                        try await store.deleteArea(area.id)
                        if expanded?.id == area.id { select(nil) }
                    } catch {
                        actionError = error.localizedDescription
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Remove “" + $0.name + "” from Areas? Your notes stay in the library.") }
        .alert("Areas", isPresented: Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })) {
            Button("OK", role: .cancel) { actionError = nil }
        } message: { Text(actionError ?? "") }
    }

    private func areaNotes(_ notes: [Note], title: String) -> some View {
        ScrollView {
            if !store.isReady {
                Text(store.loadError ?? "Opening your library…").padding()
            } else if notes.isEmpty {
                ContentUnavailableView("No notes here yet", systemImage: "note.text")
            } else {
                HomeNoteGrid(notes: notes, vault: store.audioVault, areas: store.areaCatalog)
                    .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity)
        .background { background }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private var background: some View {
        GeometryReader { geometry in
            Image("BrowsingBackground").resizable().scaledToFill()
                .frame(width: geometry.size.width, height: geometry.size.height).clipped()
        }.ignoresSafeArea().accessibilityHidden(true)
    }

    private var header: some View {
        HStack {
            Image("home-ellipse").frame(width: 44, height: 44).accessibilityHidden(true)
            Spacer(minLength: 4)
            VStack(spacing: 2) {
                Text("Areas").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Text("\(areas.count) \(areas.count == 1 ? "area" : "areas")" +
                     (store.areasReady ? " · \(unsorted.count) unsorted" : ""))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button {
                let used = Set(areas.map(\.swatch))
                let palette = AreaSwatch.allCases
                editing = AreaPreference(id: UUID().uuidString, name: "",
                                         swatch: palette.first { !used.contains($0) } ?? palette[areas.count % palette.count])
            } label: {
                Image(systemName: "plus").frame(width: 44, height: 44)
                    .background(.black.opacity(0.07), in: Circle())
            }.accessibilityLabel("New area").accessibilityIdentifier("newAreaButton")
                .disabled(!store.areasReady || store.areasBusy)
        }.padding(.vertical, 6)
    }

    private func cluster(width: CGFloat) -> some View {
        let columns = typeSize.isAccessibilitySize ? 1 : max(1, min(3, Int((width + 16) / 118)))
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns),
                         spacing: 20) {
            ForEach(Array(areas.enumerated()), id: \.element.id) { index, area in
                Button { select(area) } label: {
                    Text(area.name).font(.subheadline.bold()).multilineTextAlignment(.center)
                        .padding(7).frame(width: bubbleSize, height: bubbleSize)
                        .background { fill(area.swatch) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(area.name + ", " + countLabel(notes(in: area.id).count))
                .accessibilityIdentifier("areaBubble-" + area.name)
                .contextMenu {
                    Button("Edit name or color", systemImage: "pencil") { editing = area }
                    Button("Delete area", systemImage: "trash", role: .destructive) { deletion = area }
                }
                .modifier(AreaDrift(index: index, enabled: !reduceMotion && !typeSize.isAccessibilitySize && expanded == nil))
            }
            NavigationLink(value: AreaDestination.unsorted) {
                VStack(spacing: 4) {
                    Text("Unsorted").font(.subheadline.bold())
                    if store.areasReady { Text("\(unsorted.count)").font(.caption) }
                }
                .frame(width: bubbleSize, height: bubbleSize)
                .background(.white.opacity(0.4), in: Circle())
                .overlay(Circle().strokeBorder(.secondary.opacity(0.5), style: StrokeStyle(dash: [4])))
            }.accessibilityIdentifier("unsortedAreaButton").disabled(!store.areasReady)
        }
        .frame(maxWidth: 460)
        .padding(.vertical, 16)
    }

    private var bubbleSize: CGFloat { typeSize.isAccessibilitySize ? 172 : 84 }

    private func fill(_ swatch: AreaSwatch) -> some View {
        Circle().fill(RadialGradient(colors: [.white.opacity(0.93), swatch.color],
                                    center: .topLeading, startRadius: 0, endRadius: 85))
            .shadow(color: .purple.opacity(0.12), radius: 7, y: 4)
    }

    private func select(_ area: AreaPreference?) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24)) { expanded = area }
    }

    private func detail(_ area: AreaPreference) -> some View {
        VStack(spacing: 10) {
            Button { select(nil) } label: {
                Image(systemName: "xmark").frame(width: 44, height: 44)
            }.accessibilityLabel("Close area")
            Text(area.name).font(.title2.bold())
            Text(countLabel(notes(in: area.id).count)).font(.subheadline)
            Text("No daily snapshot yet.").font(.footnote)
            Button {
                path.append(AreaDestination.area(area.id))
            } label: {
                Text("Open notes").frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("openAreaNotes")
        }
        .multilineTextAlignment(.center)
        .padding(30)
        .frame(minWidth: 244, minHeight: 244)
        .background {
            fill(area.swatch)
                .gesture(DragGesture(minimumDistance: 30).onEnded {
                    if $0.translation.height > 48 { select(nil) }
                })
        }
    }
}

private struct AreaDrift: ViewModifier {
    let index: Int
    let enabled: Bool
    @GestureState private var nudge = CGSize.zero

    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: !enabled)) { time in
            let phase = time.date.timeIntervalSinceReferenceDate * 2 * .pi / Double(6 + index % 5) + Double(index)
            content.offset(x: enabled ? 6 * cos(phase) + nudge.width : 0,
                           y: enabled ? 6 * sin(phase) + nudge.height : 0)
        }
        .simultaneousGesture(DragGesture(minimumDistance: 10).updating($nudge) { drag, state, _ in
            state = CGSize(width: min(4, max(-4, drag.translation.width)), height: min(4, max(-4, drag.translation.height)))
        })
    }
}

private struct AreaEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var area: AreaPreference
    let existing: [AreaPreference]
    let save: (AreaPreference) async throws -> Void
    @State private var saving = false
    @State private var error: String?

    private var name: String { area.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var duplicate: Bool { existing.contains { $0.id != area.id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame } }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Area name", text: $area.name).accessibilityIdentifier("areaNameField")
                Picker("Color", selection: $area.swatch) {
                    ForEach(AreaSwatch.allCases) { swatch in
                        Label { Text(swatch.rawValue.capitalized) } icon: {
                            Circle().fill(swatch.color).frame(width: 16, height: 16)
                        }.tag(swatch)
                    }
                }
                if duplicate { Text("An area with this name already exists.").font(.footnote) }
                if let error { Text(error).font(.footnote) }
            }
            .navigationTitle(existing.contains { $0.id == area.id } ? "Edit area" : "New area")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let draft = AreaPreference(id: area.id, name: name, swatch: area.swatch)
                        saving = true
                        Task {
                            defer { saving = false }
                            do {
                                try await save(draft)
                                dismiss()
                            } catch {
                                self.error = error.localizedDescription
                            }
                        }
                    }.disabled(name.isEmpty || duplicate || saving).accessibilityIdentifier("saveAreaButton")
                }
            }
        }.presentationDetents([.medium, .large]).interactiveDismissDisabled(saving)
    }
}


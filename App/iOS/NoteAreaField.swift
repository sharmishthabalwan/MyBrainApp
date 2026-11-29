import SwiftUI

struct AreaPills: View {
    let areas: [AreaPreference]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), alignment: .leading)], alignment: .leading, spacing: 6) {
            ForEach(areas) { area in
                Text(area.name)
                    .font(.caption)
                    .lineLimit(2)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(area.swatch.color, in: Capsule())
            }
        }
    }
}

struct NoteAreaField: View {
    @ObservedObject var store: LibraryStore
    let noteID: UUID
    @State private var expanded = false
    @State private var error: String?

    private var selected: Set<String> { store.areaCatalog.memberships[noteID, default: []] }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() }
            } label: {
                HStack {
                    Text("Areas")
                    Spacer()
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("editNoteAreasButton")
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")

            if let message = store.areasError {
                Text(message).font(.footnote)
                Button("Retry Areas") { Task { await store.loadAreas() } }
                    .disabled(store.areasBusy)
            } else if expanded {
                if store.areaCatalog.areas.isEmpty {
                    Text("Create an Area from the Areas tab.").font(.footnote)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), alignment: .leading)], alignment: .leading, spacing: 10) {
                    ForEach(store.areaCatalog.areas) { area in
                        let isSelected = selected.contains(area.id)
                        Button {
                            var selection = selected
                            if isSelected { selection.remove(area.id) }
                            else { selection.insert(area.id) }
                            error = nil
                            Task {
                                do { try await store.assignAreas(selection, to: noteID) }
                                catch { self.error = error.localizedDescription }
                            }
                        } label: {
                            Text(area.name)
                                .font(.subheadline)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .frame(maxWidth: .infinity)
                                .background(area.swatch.color.opacity(isSelected ? 1 : 0.35), in: Capsule())
                                .overlay(Capsule().strokeBorder(isSelected ? Color.primary.opacity(0.55) : .clear))
                        }
                        .buttonStyle(.plain)
                        .disabled(store.areasBusy || !store.areasReady)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .accessibilityIdentifier("assignArea-" + area.id)
                    }
                }
            } else {
                AreaPills(areas: store.areaCatalog.areas.filter { selected.contains($0.id) })
            }
            if let error { Text(error).font(.footnote).accessibilityIdentifier("noteAreasError") }
        }
    }
}

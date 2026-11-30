import SwiftUI

/// Bottom row of note actions, in the style of a mail app's message toolbar.
struct NoteActionsBar: View {
    let isStarred: Bool
    let onDelete: () -> Void
    let onMove: () -> Void
    let onStar: () -> Void
    var disabled = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 0) {
            action("Delete", systemImage: "trash", identifier: "deleteNoteButton",
                   hint: "Moves this note to Recently deleted", perform: onDelete)
            action("Move", systemImage: "folder", identifier: "moveNoteButton",
                   hint: "Choose the Areas this note belongs to", perform: onMove)
            action(isStarred ? "Unstar" : "Star", systemImage: isStarred ? "star.fill" : "star",
                   identifier: "starNoteButton", hint: "Marks this note for later review", perform: onStar)
                .accessibilityValue(isStarred ? "Starred" : "Not starred")
                .foregroundStyle(isStarred ? Color.orange : Color.primary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
        .disabled(disabled)
    }

    private func action(_ title: String, systemImage: String, identifier: String,
                        hint: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            VStack(spacing: 4) {
                Image(systemName: systemImage).font(.title3)
                // At accessibility sizes the row shows icons only, like the system tab bar;
                // a long press shows the large-content viewer with the name.
                if !typeSize.isAccessibilitySize { Text(title).font(.caption) }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(hint)
        .accessibilityAddTraits(.isButton)
        .accessibilityShowsLargeContentViewer { Label(title, systemImage: systemImage) }
        .accessibilityIdentifier(identifier)
    }
}

/// Sheet for moving a note between Areas. A note can be in several Areas, so each row toggles.
struct MoveToAreaSheet: View {
    @ObservedObject var store: LibraryStore
    let noteID: UUID
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    private var selected: Set<String> { store.areaCatalog.memberships[noteID, default: []] }

    var body: some View {
        NavigationStack {
            List {
                if let message = store.areasError {
                    Section {
                        Text(message)
                        Button("Retry Areas") { Task { await store.loadAreas() } }
                            .disabled(store.areasBusy)
                    }
                } else if store.areaCatalog.areas.isEmpty {
                    Text("Create an Area from the Areas tab.")
                } else {
                    Section {
                        ForEach(store.areaCatalog.areas) { area in
                            row(area)
                        }
                    } footer: {
                        Text("A note can be in several Areas.")
                    }
                }
                if let error {
                    Text(error).font(.footnote).accessibilityIdentifier("moveNoteError")
                }
            }
            .navigationTitle("Move to Area")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("moveNoteDoneButton")
                }
            }
            .task { await store.loadAreas() }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ area: AreaPreference) -> some View {
        let isSelected = selected.contains(area.id)
        return Button {
            var selection = selected
            if isSelected { selection.remove(area.id) } else { selection.insert(area.id) }
            error = nil
            Task {
                do { try await store.assignAreas(selection, to: noteID) }
                catch { self.error = error.localizedDescription }
            }
        } label: {
            HStack(spacing: 12) {
                Circle().fill(area.swatch.color).frame(width: 14, height: 14).accessibilityHidden(true)
                Text(area.name).foregroundStyle(Color.primary)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor).accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .disabled(store.areasBusy || !store.areasReady)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("moveToArea-" + area.id)
    }
}

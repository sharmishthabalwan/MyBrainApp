import SwiftUI
import UIKit

struct NoteDetailView: View {
    @ObservedObject var store: LibraryStore
    let noteID: UUID
    @StateObject private var draft: NoteDetailDraft
    @State private var savingPin = false
    @State private var pinError: String?
    @State private var leaving = false
    @State private var showingMove = false
    @State private var confirmingDelete = false
    @State private var actionBusy = false
    @State private var actionError: String?
    @FocusState private var titleFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    init(store: LibraryStore, noteID: UUID) {
        self.store = store
        self.noteID = noteID
        _draft = StateObject(wrappedValue: store.detailDraft(for: noteID))
    }

    var body: some View {
        Group {
            if let note = store.notes.first(where: { $0.id == noteID }) {
                ScrollView {
                    fields(note)
                        .padding(24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    NoteActionsBar(onDelete: { requestDelete(note) },
                                   onMove: { showingMove = true },
                                   disabled: draft.saving || leaving || actionBusy)
                }
                .sheet(isPresented: $showingMove) {
                    MoveToAreaSheet(store: store, noteID: noteID)
                }
                .alert("Delete this note?", isPresented: $confirmingDelete) {
                    Button("Delete", role: .destructive, action: deleteAndGoBack)
                        .accessibilityIdentifier("confirmDeleteNoteButton")
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("It moves to Recently deleted, where you can restore it. Its text, recordings, transcripts, Areas and media are all kept.")
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            let requested = !note.isPinned
                            savingPin = true
                            pinError = nil
                            Task {
                                defer { savingPin = false }
                                do { try await store.setPinned(id: noteID, isPinned: requested) }
                                catch { pinError = "Could not save the pin. Try again." }
                            }
                        } label: {
                            Image(systemName: note.isPinned ? "pin.fill" : "pin")
                        }
                        .disabled(savingPin || draft.saving || leaving)
                        .accessibilityLabel(note.isPinned ? "Unpin" : "Pin")
                        .accessibilityValue(note.isPinned ? "Pinned" : "Not pinned")
                        .accessibilityIdentifier("pinNoteButton")
                    }
                }
                .task { draft.refresh(note) }
                .onChange(of: note.revision) { _, _ in draft.refresh(note) }
            } else {
                ContentUnavailableView("Note unavailable", systemImage: "note.text")
            }
        }
        .navigationTitle("Note")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: saveAndGoBack) { Image(systemName: "chevron.left") }
                    .disabled(leaving || draft.saving)
                    .accessibilityLabel("Back")
                    .accessibilityIdentifier("backFromNoteButton")
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { Task { await saveDraft() } }
        }
        .onDisappear { Task { await saveDraft() } }
    }

    private func fields(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            TextField("Title (optional)", text: $draft.title, axis: .vertical)
                .font(.largeTitle.bold())
                .focused($titleFocused)
                .disabled(draft.saving)
                .accessibilityLabel("Title, optional")
                .accessibilityIdentifier("noteTitleField")
            Text(note.textEditedAt, format: .dateTime.day().month(.wide).year().hour().minute())
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Last edited " + note.textEditedAt.formatted())
            if let error = draft.error {
                Text(error).font(.footnote).accessibilityIdentifier("inlineSaveError")
                Button("Retry save", action: saveAndGoBack)
                    .disabled(draft.saving || leaving)
                    .accessibilityIdentifier("retryInlineSaveButton")
            }
            if let pinError { Text(pinError).font(.footnote).accessibilityIdentifier("pinNoteError") }
            if let actionError { Text(actionError).font(.footnote).accessibilityIdentifier("noteActionError") }
            if let asset = note.audio, let vault = store.audioVault {
                Label("Original audio · " + asset.durationLabel, systemImage: "waveform")
                AudioPlaybackView(duration: asset.duration) { try await vault.verifiedURL(asset) }
                AudioExportButton(createdAt: asset.createdAt) { try await vault.verifiedURL(asset) }
                TranscriptSection(store: store, asset: asset).id(asset.id)
            }
            InlineNoteBody(text: $draft.body, enabled: !draft.saving)
                .overlay(alignment: .topLeading) {
                    if draft.body.isEmpty {
                        Text("Add text…")
                            .foregroundStyle(.secondary)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            NoteAreaField(store: store, noteID: noteID)
            Divider()
            if draft.saving {
                ProgressView("Saving…")
            } else {
                Label(draft.hasChanges ? "Editing" : "Saved on this iPhone",
                      systemImage: draft.hasChanges ? "pencil" : "checkmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func saveAndGoBack() {
        guard !leaving else { return }
        leaving = true
        titleFocused = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        Task {
            defer { leaving = false }
            if await draft.save(using: store.persistInlineNote) {
                store.releaseDraft(draft)
                dismiss()
            }
        }
    }

    /// A note cannot be deleted while a recording for it is still being captured or saved.
    private func requestDelete(_ note: Note) {
        actionError = nil
        let recordingIDs = Set(note.recordings.map(\.id)).union([note.id])
        let recordingBusy = !store.activeRecordingIDs.isDisjoint(with: recordingIDs)
            || store.recorder.phase == .saving
        guard !recordingBusy else {
            actionError = "A recording is still being saved. Delete the note once it has finished."
            return
        }
        confirmingDelete = true
    }

    /// Saves any edit first and deletes only once that save has finished, so the note in Recently
    /// deleted holds the latest text and is never deleted part-way through a save.
    private func deleteAndGoBack() {
        guard !leaving else { return }
        leaving = true
        actionError = nil
        titleFocused = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        Task {
            defer { leaving = false }
            guard await draft.save(using: store.persistInlineNote) else { return }
            do {
                try await store.delete(noteID: noteID)
                store.releaseDraft(draft)
                dismiss()
            } catch {
                actionError = "Could not delete the note. It is still here. Try again."
            }
        }
    }

    private func saveDraft() async {
        _ = await draft.save(using: store.persistInlineNote)
        store.releaseDraft(draft)
    }
}

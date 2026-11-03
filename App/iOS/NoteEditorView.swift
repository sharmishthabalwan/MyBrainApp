import SwiftUI

struct NoteEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var draftID: UUID
    @State private var title: String
    @State private var bodyText: String
    @State private var showingDiscardConfirmation = false
    @State private var isSaving = false
    @State private var saveError: String?
    @FocusState private var isBodyFocused: Bool
    private let original: Note?
    private let onSave: @MainActor (UUID, String, String, Int64?) async throws -> Void

    init(note: Note? = nil, onSave: @escaping @MainActor (UUID, String, String, Int64?) async throws -> Void) {
        original = note
        self.onSave = onSave
        _draftID = State(initialValue: note?.id ?? UUID())
        _title = State(initialValue: note?.title ?? "")
        _bodyText = State(initialValue: note?.content ?? "")
    }

    private var hasChanges: Bool {
        title != (original?.title ?? "") || bodyText != (original?.content ?? "")
    }

    private var hasContent: Bool {
        original?.audio != nil || !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            editorLayout
            .navigationTitle(original == nil ? "New note" : "Edit note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !dynamicTypeSize.isAccessibilitySize {
                    ToolbarItem(placement: .cancellationAction) { cancelButton }
                    ToolbarItem(placement: .confirmationAction) { saveButton }
                }
            }
            .alert("Discard your changes?", isPresented: $showingDiscardConfirmation) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) { }
            }
            .interactiveDismissDisabled(hasChanges || isSaving)
            .task {
                guard original == nil else { return }
                await Task.yield()
                isBodyFocused = true
            }
        }
    }

    @ViewBuilder
    private var editorLayout: some View {
        if dynamicTypeSize.isAccessibilitySize {
            ScrollView { editorFields }
                .scrollDismissesKeyboard(.interactively)
        } else { editorFields }
    }

    private var editorFields: some View {
            VStack(alignment: .leading, spacing: 16) {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 12) { cancelButton; saveButton }
                        .buttonStyle(.bordered)
                        .tint(.primary)
                }
                if let saveError {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(saveError)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("saveErrorMessage")
                        Button("Retry save", action: save)
                            .tint(.primary)
                            .disabled(isSaving || !hasContent)
                            .accessibilityIdentifier("retrySaveButton")
                    }
                    .font(.subheadline)
                }
                TextField("Title (optional)", text: $title,
                          prompt: Text(dynamicTypeSize.isAccessibilitySize ? "Title" : "Title (optional)")
                            .foregroundColor(.primary.opacity(0.65)), axis: .vertical)
                    .font(.title2.bold())
                    .disabled(isSaving)
                    .accessibilityLabel("Title, optional")
                    .accessibilityIdentifier("noteTitleField")
                Divider()
                TextEditor(text: $bodyText)
                    .frame(minHeight: dynamicTypeSize.isAccessibilitySize ? 300 : 44)
                    .focused($isBodyFocused)
                    .scrollContentBackground(.hidden)
                    .disabled(isSaving)
                    .accessibilityLabel("Note text")
                    .accessibilityIdentifier("noteBodyEditor")
                    .overlay(alignment: .topLeading) {
                        if bodyText.isEmpty {
                            Text("Write or paste text or a link…")
                                .foregroundStyle(.primary.opacity(0.65))
                                .padding(.top, 8)
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                Text("Text and links only. Images aren’t supported yet.")
                    .font(.footnote)
                    .foregroundStyle(.primary.opacity(0.65))
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("pasteSupportHint")
            }
            .padding(24)
    }

    private var cancelButton: some View {
        Button("Cancel") {
            if hasChanges { showingDiscardConfirmation = true }
            else { dismiss() }
        }
        .disabled(isSaving)
        .frame(minHeight: 44)
    }

    private var saveButton: some View {
        Button(isSaving ? "Saving…" : "Save", action: save)
            .disabled(!hasContent || isSaving)
            .frame(minHeight: 44)
            .accessibilityLabel(isSaving ? "Saving note" : "Save note")
            .accessibilityIdentifier("saveNoteButton")
    }

    private func save() {
        guard hasContent, !isSaving else { return }
        isSaving = true
        saveError = nil
        // Capture this attempt before suspension; retry retains the draft's stable ID.
        let id = draftID
        let currentTitle = title
        let content = bodyText
        let revision = original?.revision
        Task { @MainActor in
            defer { isSaving = false }
            do {
                try await onSave(id, currentTitle, content, revision)
                dismiss()
            } catch {
                saveError = (error as? NoteStoreError ?? .saveFailed).localizedDescription
            }
        }
    }
}

import SwiftUI
import PhotosUI
import UIKit

struct MediaPreviewRoot: View {
    @StateObject private var model = MediaPreviewModel()
    @State private var editor = false
    @State private var settings = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Photo capture preview").font(.subheadline).foregroundStyle(.secondary)
                    if let error = model.error { Text(error).foregroundStyle(.red) }
                    if model.notes.isEmpty { ContentUnavailableView("Your photo notes", systemImage: "photo.on.rectangle.angled", description: Text("Save photos with an optional title and text.")) }
                    ForEach(model.notes, id: \.note.id) { note in
                        NavigationLink {
                            MediaSavedDetail(model: model, snapshot: note)
                        } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                MediaSavedImage(model: model, snapshot: note, photo: note.photos[0])
                                    .frame(height: 180).clipped().clipShape(RoundedRectangle(cornerRadius: 16))
                                Text(note.note.title.isEmpty ? (note.note.body.isEmpty ? "Photo note" : note.note.body) : note.note.title)
                                    .font(.headline).foregroundStyle(.primary)
                                Text("\(note.photos.count) photos").font(.subheadline).foregroundStyle(.secondary)
                            }.padding().background(.thinMaterial, in: RoundedRectangle(cornerRadius: 22))
                        }.buttonStyle(.plain).accessibilityIdentifier("photoNote-\(note.note.id)")
                    }
                }.padding()
            }
            .navigationTitle("Photo notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button { settings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel("Media settings").accessibilityIdentifier("mediaSettings") }
                ToolbarItem(placement: .topBarTrailing) { Button { editor = true } label: { Image(systemName: "plus") }.accessibilityLabel("New photo note").accessibilityIdentifier("newPhotoNote").disabled(!model.ready) }
            }
            .sheet(isPresented: $editor) { MediaPhotoEditor(model: model) }
            .sheet(isPresented: $settings) { MediaSettingsView(model: model) }
            .task { await model.load() }
        }.tint(Color(red: 0.72, green: 0.07, blue: 0.23))
    }
}
struct MediaPhotoEditor: View {
    @ObservedObject var model: MediaPreviewModel
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var text = ""
    @State private var photos: [MediaDraftPhoto] = []
    @State private var picked: [PhotosPickerItem] = []
    @State private var pending: [(UUID, PhotosPickerItem)] = []
    @State private var staged: [UUID: MediaDraftPhoto] = [:]
    @State private var noteID = UUID()
    @State private var transaction = UUID()
    @State private var busy = false
    @State private var error: String?
    @State private var initialSamplesLoaded = false
    private var remaining: Int { max(0, min(model.limits.maximumPhotosPerNote, MediaBudget().maximumFiles) - photos.count) }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title (optional)", text: $title).accessibilityIdentifier("mediaTitle")
                    TextField("Add text (optional)", text: $text, axis: .vertical).lineLimit(2...6).accessibilityIdentifier("mediaBody")
                }
                Section {
                    PhotosPicker(selection: $picked, maxSelectionCount: max(1, remaining), selectionBehavior: .ordered, matching: .images, preferredItemEncoding: .current) {
                        Label("Add photos", systemImage: "photo.badge.plus")
                    }.disabled(busy || remaining == 0 || !pending.isEmpty).accessibilityIdentifier("choosePhotos")
                    Text("\(photos.count) of \(model.limits.maximumPhotosPerNote) photos").accessibilityIdentifier("draftPhotoCount")
                    if remaining == 0 { Text("Photo limit reached. Remove an unsaved photo or change the limit in Settings.").font(.footnote).foregroundStyle(.secondary) }
                }
                if busy { Section { ProgressView("Preparing photos…").accessibilityIdentifier("mediaProgress") } }
                if let error {
                    Section {
                        Text(error).foregroundStyle(.red).accessibilityIdentifier("mediaError")
                        if !pending.isEmpty { Button("Retry selected photos") { Task { await loadPending() } }.accessibilityIdentifier("retryPhotos") }
                    }
                }
                if !photos.isEmpty {
                    Section("Photos · selection order") {
                        ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                            HStack(spacing: 12) {
                                if let image = UIImage(data: photo.thumbnail) { Image(uiImage: image).resizable().scaledToFill().frame(width: 80, height: 60).clipped().clipShape(RoundedRectangle(cornerRadius: 8)) }
                                VStack(alignment: .leading) { Text("Photo \(index + 1)").font(.headline); Text(photo.selection.filename).font(.caption).lineLimit(1) }
                                Spacer()
                                Button { photos.removeAll { $0.id == photo.id }; transaction = UUID() } label: { Image(systemName: "xmark.circle") }
                                    .buttonStyle(.borderless).accessibilityLabel("Remove photo \(index + 1)").accessibilityIdentifier("removePhoto-\(index)")
                            }
                        }
                    }
                }
            }
            .navigationTitle("New photo note").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(busy).accessibilityIdentifier("cancelPhotoNote") }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { Task { await save() } }.disabled(busy || photos.isEmpty || !pending.isEmpty).accessibilityIdentifier("savePhotoNote") }
            }
            .interactiveDismissDisabled(busy)
            .onChange(of: title) { _, _ in transaction = UUID() }
            .onChange(of: text) { _, _ in transaction = UUID() }
            .onChange(of: picked) { _, items in
                guard !items.isEmpty else { return }
                pending = items.map { (UUID(), $0) }; staged = [:]; picked = []
                Task { await loadPending() }
            }
            .task {
                guard !initialSamplesLoaded else { return }; initialSamplesLoaded = true
                let args = ProcessInfo.processInfo.arguments
                if let index = args.firstIndex(of: "--media-test-draft-count"), index + 1 < args.count, let count = Int(args[index + 1]), (1...11).contains(count) {
                    do { photos = try await model.samples(count) } catch { self.error = "Sample photos could not be prepared." }
                }
            }
        }
    }
    private func loadPending() async {
        busy = true; error = nil; defer { busy = false }
        do {
            guard pending.count <= remaining else { throw MediaFailure.photoCount }
            for (id, item) in pending where staged[id] == nil { staged[id] = try await model.importPhoto(item, id: id) }
            guard pending.count <= remaining else { throw MediaFailure.photoCount }
            photos.append(contentsOf: pending.compactMap { staged[$0.0] }); pending = []; staged = [:]; transaction = UUID()
        } catch { self.error = "Selected photos could not all be loaded. Your text and selected batch are kept for retry." }
    }
    private func save() async {
        busy = true; error = nil; defer { busy = false }
        do {
            guard photos.count <= model.limits.maximumPhotosPerNote else { throw MediaFailure.photoCount }
            try await model.save(MediaNote(id: noteID, title: title, body: text, areas: [], pinned: false), photos: photos, transaction: transaction)
            dismiss()
        } catch { self.error = "Could not save this photo note. Your draft and photos are still here." }
    }
}
struct MediaSettingsView: View {
    @ObservedObject var model: MediaPreviewModel
    @Environment(\.dismiss) private var dismiss
    @State private var count = ""
    @State private var duration = ""
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                Section("Photos") { HStack { Text("Maximum photos per note"); Spacer(); MediaNumericField(text: $count, label: "Maximum photos per note", identifier: "photoLimitSetting", keyboard: .numberPad).frame(width: 90, height: 44) } }
                Section("Video duration") {
                    HStack { Text("Seconds per video"); Spacer(); MediaNumericField(text: $duration, label: "Seconds per video", identifier: "videoLimitSetting", keyboard: .decimalPad).frame(width: 90, height: 44) }
                    Text("Saved for the upcoming video importer. Video capture and playback are not available in this preview.").font(.footnote).foregroundStyle(.secondary)
                }
                Section { Text("Changing limits keeps every photo already saved. New selections use these settings.").font(.footnote) }
                if let error { Text(error).foregroundStyle(.red).accessibilityIdentifier("settingsError") }
            }
            .navigationTitle("Media settings")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") {
                    Task {
                        guard let count = Int(count), let duration = Double(duration) else { error = "Enter a positive photo count and duration."; return }
                        do { try await model.settings(MediaLimits(maximumPhotosPerNote: count, maximumVideoDurationSeconds: duration)); dismiss() }
                        catch { self.error = "Settings were not saved. Enter positive values and try again." }
                    }
                }.accessibilityIdentifier("saveMediaSettings") }
            }
            .onAppear { count = String(model.limits.maximumPhotosPerNote); duration = String(format: "%g", model.limits.maximumVideoDurationSeconds) }
        }
    }
}
struct MediaSavedImage: View {
    @ObservedObject var model: MediaPreviewModel
    var snapshot: MediaSnapshot
    var photo: PhotoRecord
    @State private var data: Data?
    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFit() }
            else { ProgressView() }
        }.task { data = await model.thumbnail(photo, in: snapshot) }
    }
}
struct MediaSavedDetail: View {
    @ObservedObject var model: MediaPreviewModel
    var snapshot: MediaSnapshot
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !snapshot.note.title.isEmpty { Text(snapshot.note.title).font(.largeTitle.bold()) }
                if !snapshot.note.body.isEmpty { Text(snapshot.note.body).textSelection(.enabled) }
                Text("\(snapshot.photos.count) photos saved locally").foregroundStyle(.secondary).accessibilityIdentifier("savedPhotoCount")
                ForEach(Array(snapshot.photos.enumerated()), id: \.element.id) { index, photo in
                    MediaSavedImage(model: model, snapshot: snapshot, photo: photo).clipShape(RoundedRectangle(cornerRadius: 16))
                        .accessibilityLabel("Saved photo \(index + 1)")
                    Text("Photo \(index + 1)").font(.caption).foregroundStyle(.secondary)
                }
            }.padding()
        }.navigationTitle("Photo note").navigationBarTitleDisplayMode(.inline)
    }
}

/// Numeric preferences select their current value on focus, so entering a replacement
/// does not accidentally append to the old limit. The native clear affordance remains available.
struct MediaNumericField: UIViewRepresentable {
    @Binding var text: String
    var label: String
    var identifier: String
    var keyboard: UIKeyboardType
    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.keyboardType = keyboard; field.borderStyle = .roundedRect; field.textAlignment = .right
        field.clearButtonMode = .whileEditing; field.delegate = context.coordinator
        field.font = UIFont.preferredFont(forTextStyle: .body); field.adjustsFontForContentSizeCategory = true
        field.accessibilityLabel = label; field.accessibilityIdentifier = identifier
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        return field
    }
    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        if field.text != text { field.text = text }
    }
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    @MainActor final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: MediaNumericField
        init(parent: MediaNumericField) { self.parent = parent }
        @objc func changed(_ field: UITextField) { parent.text = field.text ?? "" }
        func textFieldDidBeginEditing(_ field: UITextField) {
            DispatchQueue.main.async { field.selectAll(nil) }
        }
        func textFieldShouldClear(_ field: UITextField) -> Bool { parent.text = ""; return true }
    }
}

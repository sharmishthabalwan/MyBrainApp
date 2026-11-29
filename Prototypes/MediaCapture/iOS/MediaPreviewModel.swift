import Foundation
import SwiftUI
import PhotosUI
import CoreTransferable
import UniformTypeIdentifiers
import ImageIO

struct ImportedPreviewPhoto: Transferable, Sendable {
    let url: URL
    let filename: String
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .resolvingSymlinksInPath().appendingPathComponent("MediaPickerStaging")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let file = directory.appendingPathComponent(UUID().uuidString)
            let source = received.file.resolvingSymlinksInPath()
            _ = try MediaValidation.regularFile(source, limit: MediaBudget().maximumPhotoBytes)
            try FileManager.default.copyItem(at: source, to: file)
            return Self(url: file, filename: received.file.lastPathComponent)
        }
    }
}
struct MediaDraftPhoto: Identifiable, Sendable {
    var id: UUID
    var selection: PhotoSelection
    var thumbnail: Data
}
actor MediaPreviewBackend {
    private let store: PhotoStore
    private let settings: MediaSettingsStore
    let root: URL
    init(root: URL) throws {
        self.root = root
        store = try PhotoStore(root: root.appendingPathComponent("Library"))
        settings = MediaSettingsStore(file: root.appendingPathComponent("Settings.json"))
    }
    func load() throws -> ([MediaSnapshot], MediaLimits) { (try store.allNotes(), try settings.load()) }
    func update(_ limits: MediaLimits) throws { try settings.save(limits) }
    func save(_ note: MediaNote, selections: [PhotoSelection], transaction: UUID) throws -> MediaSnapshot {
        try store.save(note: note, photos: selections, transactionID: transaction, limits: settings.load())
    }
    func validate(_ photo: ImportedPreviewPhoto, id: UUID) throws -> MediaDraftPhoto {
        _ = try MediaValidation.photo(photo.url, budget: store.budget)
        return MediaDraftPhoto(id: id, selection: PhotoSelection(id: id, filename: photo.filename, source: photo.url), thumbnail: try thumbnail(photo.url))
    }
    func image(_ photo: PhotoRecord, in snapshot: MediaSnapshot) throws -> Data { try thumbnail(store.photoURL(photo, in: snapshot)) }
    private func thumbnail(_ url: URL) throws -> Data {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 512, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { throw MediaFailure.invalid }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { throw MediaFailure.invalid }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw MediaFailure.invalid }; return data as Data
    }
    func fixtures(count: Int) throws -> [MediaDraftPhoto] {
        let folder = root.appendingPathComponent("SyntheticDraft")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try (0..<count).map { index in
            let url = folder.appendingPathComponent("Sample-\(index + 1).png")
            if !FileManager.default.fileExists(atPath: url.path) {
                let context = CGContext(data: nil, width: 240, height: 180, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                context.setFillColor(CGColor(red: CGFloat(index + 1) / 12, green: 0.3, blue: 0.65, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 240, height: 180))
                context.setFillColor(CGColor(gray: 1, alpha: 0.8)); context.fill(CGRect(x: 25, y: 25, width: 20 * (index + 1), height: 30))
                let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
                CGImageDestinationAddImage(destination, context.makeImage()!, nil)
                guard CGImageDestinationFinalize(destination) else { throw MediaFailure.invalid }
            }
            return try validate(ImportedPreviewPhoto(url: url, filename: "Sample \(index + 1).png"), id: UUID())
        }
    }
}

@MainActor final class MediaPreviewModel: ObservableObject {
    @Published var notes: [MediaSnapshot] = []
    @Published var limits = MediaLimits()
    @Published var error: String?
    @Published var ready = false
    private var backend: MediaPreviewBackend?
    init() {
        do {
            let args = ProcessInfo.processInfo.arguments
            let index = args.firstIndex(of: "--media-test-scope")
            let scope = index.flatMap { $0 + 1 < args.count ? UUID(uuidString: args[$0 + 1]) : nil }?.uuidString ?? "review"
            let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].resolvingSymlinksInPath()
                .appendingPathComponent("MediaPreview").appendingPathComponent(scope)
            backend = try MediaPreviewBackend(root: root)
        } catch { self.error = "The photo library could not be opened. Nothing was reset." }
    }
    func load() async {
        do {
            guard let backend else { return }
            (notes, limits) = try await backend.load(); ready = true
        } catch { self.error = "Saved photos or settings could not be read. Nothing was reset." }
    }
    func settings(_ value: MediaLimits) async throws {
        guard let backend else { throw MediaFailure.unavailable }; try await backend.update(value); limits = value
    }
    func importPhoto(_ item: PhotosPickerItem, id: UUID) async throws -> MediaDraftPhoto {
        guard !item.supportedContentTypes.contains(.livePhoto), let file = try await item.loadTransferable(type: ImportedPreviewPhoto.self), let backend else { throw MediaFailure.unsupported }
        return try await backend.validate(file, id: id)
    }
    func samples(_ count: Int) async throws -> [MediaDraftPhoto] {
        guard let backend else { throw MediaFailure.unavailable }; return try await backend.fixtures(count: count)
    }
    func save(_ note: MediaNote, photos: [MediaDraftPhoto], transaction: UUID) async throws {
        guard let backend else { throw MediaFailure.unavailable }
        _ = try await backend.save(note, selections: photos.map(\.selection), transaction: transaction)
        try await Task.checkCancellation(); await load()
    }
    func thumbnail(_ photo: PhotoRecord, in note: MediaSnapshot) async -> Data? {
        try? await backend?.image(photo, in: note)
    }
}

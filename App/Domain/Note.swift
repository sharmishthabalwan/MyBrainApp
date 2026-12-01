import Foundation

struct Note: Identifiable, Equatable, Sendable {
    let id: UUID
    var title: String
    var content: String
    let capturedText: String
    let sourceURLs: [String]
    let createdAt: Date
    /// Last change of any saved part of the note (text, recordings, media).
    let updatedAt: Date
    let captureMethod: String
    let sourcePlatform: String
    /// Guards text edits only. Pins, recordings and media do not change it.
    let revision: Int64
    /// Record shape: 1 text, 2 share capture, 3 voice, 4 uses content only model version 7 can hold
    /// (several recordings or media).
    let schemaVersion: Int64
    let capturePayloadDigest: String?
    /// Recordings in their saved order. A version 6 library has at most one.
    var recordings: [AudioAsset]
    var isPinned: Bool
    /// Set only when the title or body text changes. Library order uses this, not `updatedAt`.
    let textEditedAt: Date
    /// Set while the note is in Recently deleted; nil for a live note. Screen reads exclude such notes.
    let deletedAt: Date?
    var isDeleted: Bool { deletedAt != nil }
    /// Photos and videos in their saved order.
    var media: [MediaAsset]

    static let supportedSchemaVersions: ClosedRange<Int64> = 1...4
    static let legacySchemaVersions: ClosedRange<Int64> = 1...3

    init(id: UUID, title: String, content: String, capturedText: String, sourceURLs: [String], createdAt: Date,
         updatedAt: Date, captureMethod: String, sourcePlatform: String, revision: Int64, schemaVersion: Int64,
         capturePayloadDigest: String?, audio: AudioAsset? = nil, isPinned: Bool = false,
         recordings: [AudioAsset]? = nil, textEditedAt: Date? = nil, deletedAt: Date? = nil, media: [MediaAsset] = []) {
        self.id = id
        self.title = title
        self.content = content
        self.capturedText = capturedText
        self.sourceURLs = sourceURLs
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.captureMethod = captureMethod
        self.sourcePlatform = sourcePlatform
        self.revision = revision
        self.schemaVersion = schemaVersion
        self.capturePayloadDigest = capturePayloadDigest
        self.recordings = recordings ?? audio.map { [$0] } ?? []
        self.isPinned = isPinned
        self.textEditedAt = textEditedAt ?? updatedAt
        self.deletedAt = deletedAt
        self.media = media
    }

    /// The first recording. Existing screens show one recording per note.
    var audio: AudioAsset? { recordings.first }

    var hasSavedContent: Bool {
        !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !recordings.isEmpty || !media.isEmpty
    }

    static func orderedForLibrary(_ notes: [Note], oldestFirst: Bool) -> [Note] {
        notes.sorted { first, second in
            if first.isPinned != second.isPinned { return first.isPinned }
            if first.textEditedAt != second.textEditedAt {
                return oldestFirst ? first.textEditedAt < second.textEditedAt : first.textEditedAt > second.textEditedAt
            }
            return first.id.uuidString < second.id.uuidString
        }
    }

    var hasTitle: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var displayTitle: String {
        hasTitle ? title : (audio != nil && content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Audio recording" : content)
    }

    var previewText: String {
        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let audio { return "Audio recording · " + audio.durationLabel }
        let prefix = content.prefix(280)
        return String(prefix) + (prefix.endIndex < content.endIndex ? "…" : "")
    }

    var accessibilitySummary: String {
        hasTitle ? title + ". " + previewText : previewText
    }
}

enum NoteStoreError: LocalizedError, Equatable {
    case emptyContent, conflict, missingNote, invalidData, storeUnavailable, saveFailed

    var errorDescription: String? {
        switch self {
        case .emptyContent: "Write or paste some text before saving."
        case .conflict: "This note changed since you opened it. Your draft is still here. Copy your changes before reopening the latest note."
        case .missingNote: "This note could not be found. Your draft is still here."
        case .invalidData: "Some saved data could not be read. Your library has not been reset."
        case .storeUnavailable: "Your library could not be opened. Nothing has been reset. Please try again."
        case .saveFailed: "Your note could not be saved. Your draft is still here. Please try again."
        }
    }
}

/// Portable shape: the version 6 keys except `audio`, plus `recordings`, `media`, `textEditedAt`
/// and `deletedAt`. Decoding also accepts the version 6 shape, where `audio` held the only recording.
extension Note: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, title, content, capturedText, sourceURLs, createdAt, updatedAt, captureMethod, sourcePlatform
        case revision, schemaVersion, capturePayloadDigest, isPinned, audio, recordings, textEditedAt, deletedAt, media
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try c.decodeIfPresent(AudioAsset.self, forKey: .audio)
        let recordings = try c.decodeIfPresent([AudioAsset].self, forKey: .recordings)
        guard legacy == nil || recordings == nil else {
            throw DecodingError.dataCorruptedError(forKey: .recordings, in: c, debugDescription: "Both audio and recordings")
        }
        self.init(id: try c.decode(UUID.self, forKey: .id), title: try c.decode(String.self, forKey: .title),
                  content: try c.decode(String.self, forKey: .content),
                  capturedText: try c.decode(String.self, forKey: .capturedText),
                  sourceURLs: try c.decode([String].self, forKey: .sourceURLs),
                  createdAt: try c.decode(Date.self, forKey: .createdAt), updatedAt: try c.decode(Date.self, forKey: .updatedAt),
                  captureMethod: try c.decode(String.self, forKey: .captureMethod),
                  sourcePlatform: try c.decode(String.self, forKey: .sourcePlatform),
                  revision: try c.decode(Int64.self, forKey: .revision), schemaVersion: try c.decode(Int64.self, forKey: .schemaVersion),
                  capturePayloadDigest: try c.decodeIfPresent(String.self, forKey: .capturePayloadDigest),
                  audio: legacy, isPinned: try c.decode(Bool.self, forKey: .isPinned), recordings: recordings,
                  textEditedAt: try c.decodeIfPresent(Date.self, forKey: .textEditedAt),
                  deletedAt: try c.decodeIfPresent(Date.self, forKey: .deletedAt),
                  media: try c.decodeIfPresent([MediaAsset].self, forKey: .media) ?? [])
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(content, forKey: .content)
        try c.encode(capturedText, forKey: .capturedText)
        try c.encode(sourceURLs, forKey: .sourceURLs)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(updatedAt, forKey: .updatedAt)
        try c.encode(captureMethod, forKey: .captureMethod)
        try c.encode(sourcePlatform, forKey: .sourcePlatform)
        try c.encode(revision, forKey: .revision)
        try c.encode(schemaVersion, forKey: .schemaVersion)
        try c.encodeIfPresent(capturePayloadDigest, forKey: .capturePayloadDigest)
        try c.encode(isPinned, forKey: .isPinned)
        try c.encode(recordings, forKey: .recordings)
        try c.encode(textEditedAt, forKey: .textEditedAt)
        try c.encodeIfPresent(deletedAt, forKey: .deletedAt)
        try c.encode(media, forKey: .media)
    }
}

enum MediaKind: String, Codable, Sendable {
    case photo, video
}

/// A photo or video kept with a note. Field meanings follow the photo-notes prototype:
/// `uniformType` is the file's Uniform Type Identifier, `orientation` the EXIF value (1 to 8),
/// `duration` seconds for a video and 0 for a photo, `checksum` the lowercase SHA-256 of the file.
/// Order within the note is its position in `Note.media`.
struct MediaAsset: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let noteID: UUID
    let kind: MediaKind
    let relativePath: String
    let originalFilename: String
    let uniformType: String
    let createdAt: Date
    let byteCount: Int64
    let checksum: String
    let pixelWidth: Int
    let pixelHeight: Int
    let orientation: Int
    let duration: Double

    /// Engineering ceilings from the prototype budgets. The product limits (10 photos, 60-second
    /// videos, both configurable) belong to the capture screens, not to storage.
    static let maximumPhotoBytes: Int64 = 32 * 1024 * 1024
    static let maximumVideoBytes: Int64 = 128 * 1024 * 1024
    static let maximumDimension = 8192

    static func fileExtension(kind: MediaKind, uniformType: String) -> String? {
        switch (kind, uniformType) {
        case (.photo, "public.jpeg"): "jpg"
        case (.photo, "public.heic"): "heic"
        case (.photo, "public.png"): "png"
        case (.video, "com.apple.quicktime-movie"): "mov"
        case (.video, "public.mpeg-4"): "mp4"
        default: nil
        }
    }

    static func relativePath(id: UUID, kind: MediaKind, uniformType: String) -> String? {
        fileExtension(kind: kind, uniformType: uniformType).map { "Files/\(id.uuidString).\($0)" }
    }

    var maximumBytes: Int64 { kind == .photo ? Self.maximumPhotoBytes : Self.maximumVideoBytes }

    func validate() throws {
        guard relativePath == Self.relativePath(id: id, kind: kind, uniformType: uniformType),
              !originalFilename.isEmpty, originalFilename.utf8.count <= 1024, !originalFilename.contains("\0"),
              createdAt.timeIntervalSinceReferenceDate.isFinite,
              byteCount > 0, byteCount <= maximumBytes,
              checksum.count == 64, checksum.allSatisfy({ "0123456789abcdef".contains($0) }),
              pixelWidth > 0, pixelHeight > 0, pixelWidth <= Self.maximumDimension, pixelHeight <= Self.maximumDimension,
              (1...8).contains(orientation), duration.isFinite,
              kind == .photo ? duration == 0 : duration > 0 else { throw NoteStoreError.invalidData }
    }
}

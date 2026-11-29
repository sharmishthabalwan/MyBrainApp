import Foundation
import CryptoKit
import ImageIO
import AVFoundation

struct MediaLimits: Codable, Equatable, Sendable {
    var maximumPhotosPerNote = 10
    var maximumVideoDurationSeconds = 60.0
    func validate() throws {
        guard maximumPhotosPerNote > 0, maximumVideoDurationSeconds.isFinite,
              maximumVideoDurationSeconds > 0 else { throw MediaFailure.invalidConfiguration }
    }
}

/// Prototype engineering budgets, separate from the two configurable product limits.
/// These values require phone benchmarking/review before live integration.
struct MediaBudget: Sendable {
    var maximumPhotoBytes = 32 * 1024 * 1024
    var maximumAggregatePhotoBytes = 320 * 1024 * 1024
    var maximumPhotoPixels = 50_000_000
    var maximumPhotoDimension = 8192
    var maximumVideoBytes = 128 * 1024 * 1024
    var maximumManifestBytes = 4 * 1024 * 1024
    var maximumFiles = 1024
}

enum MediaFailure: Error, Equatable {
    case invalidConfiguration, photoCount, videoDuration, unsupported, invalid, budget, unavailable
    case unsafePath, destinationExists, stale, wrongTransaction, interrupted, locked
}

struct MediaNote: Codable, Equatable, Sendable {
    var id: UUID
    var title: String
    var body: String
    var areas: [String]
    var pinned: Bool
}
struct PhotoMetadata: Codable, Equatable, Sendable {
    var type: String
    var width: Int
    var height: Int
    var orientation: Int
}
struct PhotoRecord: Codable, Equatable, Sendable {
    var id: UUID
    var filename: String
    var bytes: Int
    var sha256: String
    var metadata: PhotoMetadata
    var path: String { "\(id.uuidString).original" }
}
struct MediaSnapshot: Codable, Equatable, Sendable {
    var format = "jot.media.prototype.v1"
    var transactionID: UUID
    var previousSnapshotID: UUID?
    var note: MediaNote
    var photos: [PhotoRecord]
}
struct PhotoSelection: Sendable {
    var id: UUID
    var filename: String
    var source: URL
}

func mediaEncode<T: Encodable>(_ value: T) throws -> Data {
    let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return try encoder.encode(value)
}
func mediaHash(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}
func mediaFileHash(_ url: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom: url); defer { try? handle.close() }
    var digest = SHA256()
    while let block = try handle.read(upToCount: 128 * 1024), !block.isEmpty { digest.update(data: block) }
    return digest.finalize().map { String(format: "%02x", $0) }.joined()
}

struct MediaValidation {
    static func regularFile(_ url: URL, limit: Int) throws -> Int {
        guard url.isFileURL, url.standardizedFileURL.path == url.resolvingSymlinksInPath().path else { throw MediaFailure.unsafePath }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true, let count = values.fileSize, count > 0 else { throw MediaFailure.invalid }
        guard count <= limit else { throw MediaFailure.budget }; return count
    }
    static func photo(_ url: URL, budget: MediaBudget) throws -> PhotoMetadata {
        _ = try regularFile(url, limit: budget.maximumPhotoBytes)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) == 1, let type = CGImageSourceGetType(source) as String?,
              ["public.png", "public.jpeg", "public.heic"].contains(type),
              let values = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = values[kCGImagePropertyPixelWidth] as? Int,
              let height = values[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= budget.maximumPhotoDimension, height <= budget.maximumPhotoDimension,
              Int64(width) * Int64(height) <= budget.maximumPhotoPixels else { throw MediaFailure.unsupported }
        // A bounded decode checks that a metadata-only/truncated file is not accepted as a complete image.
        guard CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
              kCGImageSourceThumbnailMaxPixelSize: 64, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) != nil else { throw MediaFailure.invalid }
        return PhotoMetadata(type: type, width: width, height: height, orientation: values[kCGImagePropertyOrientation] as? Int ?? 1)
    }
    @MainActor static func video(_ url: URL, limits: MediaLimits, budget: MediaBudget) async throws -> Double {
        try limits.validate(); _ = try regularFile(url, limit: budget.maximumVideoBytes)
        guard ["mov", "mp4"].contains(url.pathExtension.lowercased()) else { throw MediaFailure.unsupported }
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        let seconds = CMTimeGetSeconds(duration)
        guard seconds.isFinite, seconds > 0 else { throw MediaFailure.invalid }
        guard seconds <= limits.maximumVideoDurationSeconds else { throw MediaFailure.videoDuration }
        guard try await asset.load(.isPlayable), try await !asset.load(.hasProtectedContent) else { throw MediaFailure.unsupported }
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard tracks.count == 1 else { throw MediaFailure.unsupported }
        let track = tracks[0]
        let size = try await track.load(.naturalSize), rate = try await track.load(.nominalFrameRate)
        let formats = try await track.load(.formatDescriptions)
        guard size.width > 0, size.height > 0, max(size.width, size.height) <= 4096,
              size.width * size.height <= 4096 * 2160, rate.isFinite, rate >= 0, rate <= 60,
              !formats.isEmpty, formats.allSatisfy({ [kCMVideoCodecType_H264, kCMVideoCodecType_HEVC].contains(CMFormatDescriptionGetMediaSubType($0)) }) else { throw MediaFailure.unsupported }
        return seconds
    }
}

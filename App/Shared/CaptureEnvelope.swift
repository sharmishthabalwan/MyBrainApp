import CryptoKit
import Foundation

struct CapturePayload: Codable, Equatable, Sendable {
    let version: Int
    let id: UUID
    let capturedAtMilliseconds: Int64
    let sourceText: String
    let sourceURLs: [String]
    let title: String
    let content: String

    init(id: UUID = UUID(), capturedAt: Date = .now, sourceText: String, sourceURLs: [String], title: String = "") {
        version = 1
        self.id = id
        capturedAtMilliseconds = Int64(capturedAt.timeIntervalSince1970 * 1000)
        self.sourceText = sourceText
        self.sourceURLs = sourceURLs
        self.title = title
        var parts = sourceText.isEmpty ? [] : [sourceText]
        parts += sourceURLs.filter { !sourceText.contains($0) }
        content = parts.joined(separator: "\n\n")
    }

    var capturedAt: Date { Date(timeIntervalSince1970: Double(capturedAtMilliseconds) / 1000) }

    func validate() throws {
        guard version == 1 else { throw CaptureError.unsupportedVersion }
        guard capturedAtMilliseconds > 0, capturedAtMilliseconds < 253_402_300_800_000,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw CaptureError.invalidData }
        guard sourceText.utf8.count <= 1_048_576, content.utf8.count <= 1_048_576,
              title.utf8.count <= 1_048_576, sourceURLs.count <= 10 else { throw CaptureError.tooLarge }
        for raw in sourceURLs {
            guard raw.utf8.count <= 16_384 else { throw CaptureError.tooLarge }
            guard let components = URLComponents(string: raw),
                  ["http", "https"].contains(components.scheme?.lowercased() ?? ""),
                  let host = components.host, !host.isEmpty else { throw CaptureError.unsupported }
        }
    }
}

struct CaptureEnvelope: Codable, Equatable, Sendable {
    let payload: CapturePayload
    let digest: String
    static let maximumBytes = 2_097_152

    init(payload: CapturePayload) throws {
        try payload.validate()
        self.payload = payload
        digest = try Self.digest(of: payload)
        guard try encoded().count <= Self.maximumBytes else { throw CaptureError.tooLarge }
    }

    func validated() throws -> CaptureEnvelope {
        try payload.validate()
        guard try Self.digest(of: payload) == digest else { throw CaptureError.invalidData }
        guard try encoded().count <= Self.maximumBytes else { throw CaptureError.tooLarge }
        return self
    }

    func encoded() throws -> Data {
        try Self.encoder().encode(self)
    }

    static func decode(_ data: Data) throws -> CaptureEnvelope {
        guard data.count <= maximumBytes else { throw CaptureError.tooLarge }
        do { return try JSONDecoder().decode(Self.self, from: data).validated() }
        catch let error as CaptureError { throw error }
        catch { throw CaptureError.invalidData }
    }

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    private static func digest(of payload: CapturePayload) throws -> String {
        SHA256.hash(data: try encoder().encode(payload)).map { String(format: "%02x", $0) }.joined()
    }
}

enum CaptureError: LocalizedError, Equatable {
    case unsupported, unsupportedVersion, tooLarge, invalidData, inboxUnavailable, conflict, writeFailed

    var errorDescription: String? {
        switch self {
        case .unsupported: "Share plain text or an HTTP/HTTPS link. Images and files aren’t supported yet."
        case .unsupportedVersion: "This shared item needs a newer version of MyBrain. It has been kept for later."
        case .tooLarge: "This capture is too large. Use up to 1 MiB of text and 10 web links; nothing has been truncated."
        case .invalidData: "This shared item could not be read safely. It has not been discarded."
        case .inboxUnavailable: "Shared storage is unavailable. This capture has not been saved. Please check the app’s setup and try again."
        case .conflict: "A different capture already uses this identifier. Nothing has been overwritten."
        case .writeFailed: "This capture could not be saved. Keep this screen open and try again."
        }
    }
}

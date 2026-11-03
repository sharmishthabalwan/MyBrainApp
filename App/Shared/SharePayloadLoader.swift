import Foundation
import UniformTypeIdentifiers

struct SharedInput: Equatable, Sendable {
    let text: String
    let urls: [String]
}

enum SharePayloadLoader {
    static func load(_ providers: [NSItemProvider]) async throws -> SharedInput {
        guard !providers.isEmpty, providers.count <= 20 else { throw CaptureError.unsupported }
        var texts: [String] = []
        var urls: [String] = []
        for provider in providers {
            guard !provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) else { throw CaptureError.unsupported }
            var urlString: String?
            if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                let item = try await loadItem(provider, type: UTType.url.identifier)
                if let raw = item as? String { urlString = raw }
                else if let url = item as? URL { urlString = url.absoluteString }
                else if let bytes = item as? Data { urlString = String(data: bytes, encoding: .utf8) }
                guard let urlString else { throw CaptureError.unsupported }
                urls.append(urlString)
            }
            let textType = [UTType.utf8PlainText.identifier, UTType.plainText.identifier]
                .first { provider.hasItemConformingToTypeIdentifier($0) }
            if let textType {
                let item = try await loadItem(provider, type: textType)
                let text: String?
                if let value = item as? String { text = value }
                else if let value = item as? Data { text = String(data: value, encoding: .utf8) }
                else { text = nil }
                guard let text else { throw CaptureError.unsupported }
                // A URL's alternative text representation is not a second text item.
                if text != urlString { texts.append(text) }
            } else if urlString == nil {
                throw CaptureError.unsupported
            }
            guard urls.count <= 10, texts.reduce(0, { $0 + $1.utf8.count }) <= 1_048_576 else {
                throw CaptureError.tooLarge
            }
        }
        let input = SharedInput(text: texts.joined(separator: "\n\n"), urls: urls)
        try CapturePayload(sourceText: input.text, sourceURLs: input.urls).validate()
        return input
    }

    private static func loadItem(_ provider: NSItemProvider, type: String) async throws -> NSSecureCoding {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadItem(forTypeIdentifier: type, options: nil) { item, error in
                if let error { continuation.resume(throwing: error) }
                else if let item { continuation.resume(returning: item) }
                else { continuation.resume(throwing: CaptureError.unsupported) }
            }
        }
    }
}

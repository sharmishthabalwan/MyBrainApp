import Foundation
import Darwin

struct MediaSettingsStore {
    let file: URL
    func load() throws -> MediaLimits {
        guard FileManager.default.fileExists(atPath: file.path) else { return MediaLimits() }
        _ = try MediaValidation.regularFile(file, limit: 4096)
        let limits = try JSONDecoder().decode(MediaLimits.self, from: Data(contentsOf: file))
        try limits.validate(); return limits
    }
    func save(_ limits: MediaLimits) throws {
        try limits.validate()
        if FileManager.default.fileExists(atPath: file.path) { _ = try MediaValidation.regularFile(file, limit: 4096) }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try mediaEncode(limits).write(to: file, options: .atomic)
        let handle = try FileHandle(forWritingTo: file); defer { try? handle.close() }; try handle.synchronize()
        let fd = open(file.deletingLastPathComponent().path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard fd >= 0 else { throw MediaFailure.unsafePath }; defer { close(fd) }
        guard fsync(fd) == 0 else { throw MediaFailure.unavailable }
    }
}

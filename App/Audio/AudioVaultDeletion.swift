import Foundation

extension AudioVault {
    /// Removes a saved original after its note was permanently deleted from Recently deleted.
    /// The caller must already have committed the database deletion and had the person confirm it.
    /// Any leftover recovery copy or journal for the same recording goes too, so recovery cannot
    /// bring the deleted recording back.
    func removeDeletedOriginal(_ asset: AudioAsset) throws {
        try asset.validate()
        let manager = FileManager.default
        let candidates = [
            root.appendingPathComponent(asset.relativePath),
            root.appendingPathComponent("Staging/\(asset.id.uuidString).m4a"),
            root.appendingPathComponent("Staging/\(asset.id.uuidString).json"),
        ]
        for url in candidates where manager.fileExists(atPath: url.path) {
            try manager.removeItem(at: url)
        }
    }
}

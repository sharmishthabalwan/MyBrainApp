import Foundation

// Both processes resolve the real entitled container; no private-container fallback.
enum SharedCaptureLocation {
    static let groupID = "group.local.mybrainapp.preview"

    static func directory(testSession: UUID? = nil) throws -> URL {
        guard let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) else {
            throw CaptureError.inboxUnavailable
        }
        #if DEBUG
        if let testSession {
            return root.appendingPathComponent("UITests", isDirectory: true)
                .appendingPathComponent(testSession.uuidString, isDirectory: true)
                .appendingPathComponent("Inbox", isDirectory: true)
        }
        #endif
        return root.appendingPathComponent("Inbox", isDirectory: true)
    }

    // Used only while an end-to-end test is sharing from a separate host app.
    // The namespace is still inside the real App Group, not a private test directory.
    static func extensionTestSession() -> UUID? {
        #if DEBUG
        guard let defaults = UserDefaults(suiteName: groupID),
              let expires = defaults.object(forKey: "shareUITestExpires") as? Date, expires > .now,
              let raw = defaults.string(forKey: "shareUITestSession") else { return nil }
        return UUID(uuidString: raw)
        #else
        return nil
        #endif
    }
}

actor CaptureInbox {
    let directory: URL

    init(directory: URL) { self.directory = directory }

    func enqueue(_ envelope: CaptureEnvelope) throws {
        _ = try envelope.validated()
        try prepareDirectory()
        let url = directory.appendingPathComponent(envelope.payload.id.uuidString + ".json")
        try coordinatedWrite(url: url) { destination in
            if let attributes = try? FileManager.default.attributesOfItem(atPath: destination.path) {
                guard attributes[.type] as? FileAttributeType == .typeRegular else { throw CaptureError.invalidData }
            }
            if FileManager.default.fileExists(atPath: destination.path) {
                let previous = try readUncoordinated(destination)
                guard previous == envelope else { throw CaptureError.conflict }
            } else {
                let data = try envelope.encoded()
                try data.write(to: destination, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                guard try readUncoordinated(destination) == envelope else { throw CaptureError.writeFailed }
            }
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                                 ofItemAtPath: destination.path)
        }
    }

    func names() throws -> [String] {
        try prepareDirectory()
        var result: Result<[String], Error> = .failure(CaptureError.inboxUnavailable)
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: directory, options: [], error: &coordinationError) { location in
            result = Result {
                try FileManager.default.contentsOfDirectory(at: location, includingPropertiesForKeys: nil)
                    .filter { !$0.lastPathComponent.hasPrefix(".") }
                    .map(\.lastPathComponent).sorted()
            }
        }
        if coordinationError != nil { throw CaptureError.inboxUnavailable }
        return try result.get()
    }

    func read(name: String) throws -> CaptureEnvelope {
        let url = try itemURL(name)
        var result: Result<CaptureEnvelope, Error> = .failure(CaptureError.invalidData)
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { location in
            result = Result { try readUncoordinated(location) }
        }
        if coordinationError != nil { throw CaptureError.invalidData }
        let envelope = try result.get()
        guard envelope.payload.id.uuidString + ".json" == name else { throw CaptureError.invalidData }
        return envelope
    }

    func acknowledge(name: String, digest: String) throws {
        let url = try itemURL(name)
        try coordinatedWrite(url: url) { location in
            guard try readUncoordinated(location).digest == digest else { throw CaptureError.conflict }
            try FileManager.default.removeItem(at: location)
        }
    }

    private func prepareDirectory() throws {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let values = try directory.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey])
            guard values.isSymbolicLink != true, values.isDirectory == true else { throw CaptureError.inboxUnavailable }
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                                 ofItemAtPath: directory.path)
        } catch { throw CaptureError.inboxUnavailable }
    }

    private func itemURL(_ name: String) throws -> URL {
        try prepareDirectory()
        guard name.hasSuffix(".json"), name.count == 41,
              let id = UUID(uuidString: String(name.dropLast(5))),
              id.uuidString + ".json" == name else { throw CaptureError.invalidData }
        return directory.appendingPathComponent(name)
    }

    private func readUncoordinated(_ url: URL) throws -> CaptureEnvelope {
        let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey])
        guard values.isSymbolicLink != true, values.isRegularFile == true else { throw CaptureError.invalidData }
        guard let size = values.fileSize, size <= CaptureEnvelope.maximumBytes else { throw CaptureError.tooLarge }
        return try CaptureEnvelope.decode(Data(contentsOf: url))
    }

    private func coordinatedWrite(url: URL, operation: (URL) throws -> Void) throws {
        var result: Result<Void, Error> = .failure(CaptureError.writeFailed)
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &coordinationError) { location in
            result = Result { try operation(location) }
        }
        if coordinationError != nil { throw CaptureError.writeFailed }
        try result.get()
    }
}

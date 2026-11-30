import Foundation

/// One foreground job; readiness never downloads an asset or silently changes engine.
/// A model download happens only through `installModel`, which the user starts.
actor TranscriptionService {
    private let engine: any TranscriptionEngine
    private let persistence: TranscriptPersistence
    private let vault: AudioVault
    private var activeTask: Task<Transcript, Error>?

    init(engine: any TranscriptionEngine, persistence: TranscriptPersistence, vault: AudioVault) {
        self.engine = engine
        self.persistence = persistence
        self.vault = vault
    }

    func availability() async -> TranscriptionAvailability {
        await engine.availability(requestedLocale: "en-IN")
    }

    func installModel() async throws -> TranscriptionAvailability {
        try await engine.installAssets(requestedLocale: "en-IN")
        return await availability()
    }

    func run(asset: AudioAsset) async throws -> Transcript {
        guard activeTask == nil else { throw TranscriptionFailure.busy }
        let engine = engine
        let persistence = persistence
        let vault = vault
        let task = Task<Transcript, Error> {
            try Task.checkCancellation()
            let locale: String
            switch await engine.availability(requestedLocale: "en-IN") {
            case .ready(let selected): locale = selected
            case .unavailable(let reason): throw reason
            }
            try Task.checkCancellation()
            let attempt = try await persistence.begin(asset: asset, locale: locale, engine: engine.identifier,
                runtimeVersion: ProcessInfo.processInfo.operatingSystemVersionString)
            do {
                try Task.checkCancellation()
                try await persistence.markRunning(attempt)
                let file = try await vault.verifiedURL(asset)
                let text = try await engine.transcribe(file: file, locale: locale)
                try Task.checkCancellation()
                return try await persistence.finish(attempt, text: text)
            } catch {
                let reason: TranscriptionFailure
                if error is CancellationError || Task.isCancelled { reason = .cancelled }
                else if let value = error as? TranscriptionFailure { reason = value }
                else if error is AudioCaptureError { reason = .sourceChanged }
                else { reason = .recognizerFailed }
                // A persistence failure is surfaced, never labelled as a saved transcript.
                try await persistence.fail(attempt, reason: reason)
                if error is NoteStoreError { throw error }
                throw reason
            }
        }
        activeTask = task
        defer { activeTask = nil }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    func cancel() { activeTask?.cancel() }
}

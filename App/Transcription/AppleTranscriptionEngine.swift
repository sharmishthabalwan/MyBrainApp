import Foundation
import AVFoundation
import Speech

/// Saved-file processing only. No permission requests or server fallback.
/// Apple's on-device model is downloaded only when the user asks, through `installAssets`.
actor AppleTranscriptionEngine: TranscriptionEngine {
    nonisolated let identifier = "apple.speechtranscriber"
    private var isTranscribing = false

    func availability(requestedLocale: String) async -> TranscriptionAvailability {
        guard #available(iOS 26.0, macOS 26.0, *) else { return .unavailable(.unsupportedOS) }
        guard SpeechTranscriber.isAvailable else { return .unavailable(.unsupportedDevice) }
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: requestedLocale)) else {
            return .unavailable(.unsupportedLanguage)
        }
        let module = SpeechTranscriber(locale: locale, preset: .transcription)
        guard await AssetInventory.status(forModules: [module]) == .installed else {
            return .unavailable(.assetsMissing)
        }
        return .ready(locale: locale.identifier)
    }

    func installAssets(requestedLocale: String) async throws {
        guard #available(iOS 26.0, macOS 26.0, *) else { throw TranscriptionFailure.unsupportedOS }
        guard SpeechTranscriber.isAvailable else { throw TranscriptionFailure.unsupportedDevice }
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: requestedLocale)) else {
            throw TranscriptionFailure.unsupportedLanguage
        }
        let module = SpeechTranscriber(locale: locale, preset: .transcription)
        // nil means there is nothing left to install.
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            try await request.downloadAndInstall()
        }
    }

    func transcribe(file: URL, locale: String) async throws -> String {
        guard !isTranscribing else { throw TranscriptionFailure.busy }
        isTranscribing = true
        defer { isTranscribing = false }
        try Task.checkCancellation()
        guard #available(iOS 26.0, macOS 26.0, *) else { throw TranscriptionFailure.unsupportedOS }
        switch await availability(requestedLocale: locale) {
        case .unavailable(let reason): throw reason
        case .ready(let actual):
            // A source job stores the locale selected by the readiness check.
            guard Locale(identifier: actual) == Locale(identifier: locale) else {
                throw TranscriptionFailure.unsupportedLanguage
            }
        }
        try Task.checkCancellation()
        return try await recognize(file: file, locale: locale)
    }

    @available(iOS 26.0, macOS 26.0, *)
    private func recognize(file: URL, locale: String) async throws -> String {
        let module = SpeechTranscriber(locale: Locale(identifier: locale), preset: .transcription)
        let analyzer = SpeechAnalyzer(modules: [module])
        do {
            return try await withTaskCancellationHandler {
                try await withThrowingTaskGroup(of: String.self) { group in
                    group.addTask {
                        do {
                            var text = ""
                            for try await result in module.results {
                                try Task.checkCancellation()
                                guard result.isFinal else { continue }
                                text += String(result.text.characters)
                                guard text.utf8.count <= Transcript.maximumTextBytes else {
                                    throw TranscriptionFailure.tooLong
                                }
                            }
                            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                                throw TranscriptionFailure.noSpeech
                            }
                            return text
                        } catch {
                            await analyzer.cancelAndFinishNow()
                            throw error
                        }
                    }
                    group.addTask {
                        do {
                            let audio = try AVAudioFile(forReading: file)
                            if let end = try await analyzer.analyzeSequence(from: audio) {
                                try await analyzer.finalizeAndFinish(through: end)
                            } else {
                                await analyzer.cancelAndFinishNow()
                                throw TranscriptionFailure.noSpeech
                            }
                            return ""
                        } catch {
                            await analyzer.cancelAndFinishNow()
                            throw error
                        }
                    }
                    var text = ""
                    for try await value in group { if !value.isEmpty { text = value } }
                    try Task.checkCancellation()
                    return text
                }
            } onCancel: {
                Task { await analyzer.cancelAndFinishNow() }
            }
        } catch {
            await analyzer.cancelAndFinishNow()
            if error is CancellationError || Task.isCancelled { throw TranscriptionFailure.cancelled }
            throw error as? TranscriptionFailure ?? .recognizerFailed
        }
    }
}

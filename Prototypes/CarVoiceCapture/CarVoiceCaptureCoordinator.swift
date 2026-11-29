import Foundation

/// Trusted platform adapters obtain these facts from actual platform state.
/// These flags do not grant a platform entitlement or request microphone permission.
struct CarVoiceCapability: Sendable {
    var categoryApproved: Bool
    var supportedSurfaceActive: Bool
    var microphoneGranted: Bool
    var audioFocusGranted: Bool
    var routeAvailable: Bool
    var offlineCommandsReady: Bool
    var offlinePromptsReady: Bool
    var canRecord: Bool { categoryApproved && supportedSurfaceActive && microphoneGranted && audioFocusGranted && routeAvailable && offlineCommandsReady && offlinePromptsReady }
}

struct CarVoiceReceipt: Equatable, Sendable {
    var captureID: UUID
    var noteID: UUID
}

enum CarVoicePrompt: Sendable { case greeting, confirmDiscard }
enum CarVoiceCommand: Sendable { case pause, resume, stop, discard, confirmDiscard, cancelDiscard }

/// Future bridge to Jot's existing recording/audio-vault/repository pipeline.
/// Prompts use bundled/local speech; never stream or add prompts to note audio.
/// pause stops note content capture, not a promise that a voice command listener is off.
/// stop must release owned microphone resources even when finalization throws.
/// Save is idempotent by captureID; acknowledge only after original + local note commit.
/// discard must refuse committed notes and affect only the confirmed current draft.
protocol CarVoiceBackend: Sendable {
    func prompt(_ prompt: CarVoicePrompt) async throws
    func start(captureID: UUID) async throws
    func pause(captureID: UUID) async throws
    func resume(captureID: UUID) async throws
    func stop(captureID: UUID) async throws
    func save(captureID: UUID) async throws -> CarVoiceReceipt
    func discard(captureID: UUID) async throws
}

/// Scripted offline interaction coordinator, not a recognizer or an offline LLM.
actor CarVoiceCaptureCoordinator {
    enum Phase: String, Sendable {
        case idle, greeting, starting, recording, pausing, paused, awaitingDiscardConfirmation
        case discarding, discarded, stopping, saving, saved, saveFailed, stoppedWithError, blocked
    }
    struct Status: Sendable {
        var phase = Phase.idle
        var captureID: UUID?
        var receipt: CarVoiceReceipt?
        var message: String?
    }
    private let backend: any CarVoiceBackend
    private var status = Status()
    private var stopRequested = false
    private var capabilityLost = false
    private var resumeAfterDiscardCancel = false

    init(backend: any CarVoiceBackend) { self.backend = backend }
    func current() -> Status { status }

    func start(capability: CarVoiceCapability) async -> Status {
        guard capability.canRecord else {
            capabilityLost = true
            if [.greeting, .starting].contains(status.phase) { stopRequested = true; return status }
            if [.recording, .paused, .awaitingDiscardConfirmation].contains(status.phase) { return await stopAndSave() }
            if [.pausing, .stopping, .saving, .discarding].contains(status.phase) { stopRequested = true; return status }
            if [.saveFailed, .stoppedWithError].contains(status.phase) { return status }
            status = Status(phase: .blocked, message: "Car voice capture is unavailable in this configuration.")
            return status
        }
        if ![.idle, .blocked, .saved, .discarded].contains(status.phase) { return status }
        let id = UUID(); status = Status(phase: .greeting, captureID: id)
        stopRequested = false; capabilityLost = false
        do {
            try await backend.prompt(.greeting)
            // Stop/disconnect during the greeting must not start a microphone later.
            if stopRequested || capabilityLost { status = Status(); return status }
            status.phase = .starting
            try await backend.start(captureID: id)
            status.phase = .recording
            if stopRequested || capabilityLost { return await stopAndSave() }
        } catch {
            do { try await backend.stop(captureID: id) } catch { }
            status.phase = .stoppedWithError; status.message = "Could not start. Any recoverable audio is retained."
        }
        return status
    }

    /// Spoken commands are supplied by a future separately validated local recognizer.
    /// Screen CTAs may call the same method. Stop/Pause do not ask for confirmation.
    func handle(_ command: CarVoiceCommand) async -> Status {
        switch command {
        case .stop: return await stopAndSave()
        case .pause:
            guard status.phase == .recording, let id = status.captureID else { return status }
            status.phase = .pausing
            do {
                try await backend.pause(captureID: id); status.phase = .paused
                if stopRequested || capabilityLost { return await stopAndSave() }
            } catch { return await failAndStop(id) }
        case .resume:
            guard status.phase == .paused, !capabilityLost, let id = status.captureID else { return status }
            status.phase = .starting
            do {
                try await backend.resume(captureID: id); status.phase = .recording
                if stopRequested { return await stopAndSave() }
            } catch { return await failAndStop(id) }
        case .discard:
            guard [.recording, .paused].contains(status.phase), let id = status.captureID else { return status }
            resumeAfterDiscardCancel = status.phase == .recording
            status.phase = .pausing
            do {
                // Exclude the confirmation prompt from the original note audio.
                if resumeAfterDiscardCancel { try await backend.pause(captureID: id) }
                if stopRequested || capabilityLost { status.phase = .paused; return await stopAndSave() }
                status.phase = .awaitingDiscardConfirmation
                try await backend.prompt(.confirmDiscard)
            } catch { return await failAndStop(id) }
        case .confirmDiscard:
            guard status.phase == .awaitingDiscardConfirmation, let id = status.captureID else { return status }
            status.phase = .discarding
            do { try await backend.discard(captureID: id); status.phase = .discarded }
            catch { status.phase = .stoppedWithError; status.message = "Discard failed. Audio has been retained." }
        case .cancelDiscard:
            // A recognition timeout/silence must dispatch cancel, never affirmative discard.
            guard status.phase == .awaitingDiscardConfirmation, let id = status.captureID else { return status }
            status.phase = .paused
            if resumeAfterDiscardCancel && !capabilityLost {
                status.phase = .starting
                do { try await backend.resume(captureID: id); status.phase = .recording }
                catch { return await failAndStop(id) }
            }
            if stopRequested || capabilityLost { return await stopAndSave() }
        }
        return status
    }

    func stopAndSave() async -> Status {
        if [.greeting, .starting, .pausing].contains(status.phase) { stopRequested = true; return status }
        if [.stopping, .saving, .saved, .discarding].contains(status.phase) { return status }
        guard [.recording, .paused, .awaitingDiscardConfirmation].contains(status.phase), let id = status.captureID else { return status }
        status.phase = .stopping
        do { try await backend.stop(captureID: id) }
        catch { status.phase = .stoppedWithError; status.message = "Could not finalize. Audio is not reported saved."; return status }
        return await save(id)
    }

    func interrupt() async -> Status { capabilityLost = true; return await stopAndSave() }
    func retrySave() async -> Status {
        guard status.phase == .saveFailed, let id = status.captureID else { return status }
        return await save(id)
    }
    private func failAndStop(_ id: UUID) async -> Status {
        status.phase = .stopping
        do { try await backend.stop(captureID: id) } catch { }
        status.phase = .stoppedWithError; status.message = "Capture needs recovery. Original audio has not been discarded."
        return status
    }
    private func save(_ id: UUID) async -> Status {
        status.phase = .saving; status.message = nil
        do {
            let receipt = try await backend.save(captureID: id)
            guard receipt.captureID == id else { status.phase = .saveFailed; status.message = "Saved identity did not match. Retry safely."; return status }
            status.receipt = receipt; status.phase = .saved; status.message = "Saved on this device."
        } catch { status.phase = .saveFailed; status.message = "Could not save. Audio is retained for retry." }
        return status
    }
}

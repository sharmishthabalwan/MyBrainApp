import SwiftUI

actor CarPreviewBackend: CarVoiceBackend {
    func prompt(_ prompt: CarVoicePrompt) async throws { if prompt == .greeting { try await Task.sleep(for: .seconds(4)) } }
    func start(captureID: UUID) async throws {}
    func pause(captureID: UUID) async throws {}
    func resume(captureID: UUID) async throws {}
    func stop(captureID: UUID) async throws {}
    func discard(captureID: UUID) async throws {}
    func save(captureID: UUID) async throws -> CarVoiceReceipt {
        try await Task.sleep(for: .milliseconds(350))
        return CarVoiceReceipt(captureID: captureID, noteID: captureID)
    }
}

@MainActor final class CarPreviewModel: ObservableObject {
    @Published private(set) var phase: CarVoiceCaptureCoordinator.Phase = .idle
    @Published private(set) var busy = false
    var changed: (() -> Void)?
    let fixtureMode: Bool
    private let coordinator = CarVoiceCaptureCoordinator(backend: CarPreviewBackend())
    init(fixtureMode: Bool) { self.fixtureMode = fixtureMode; if !fixtureMode { phase = .blocked } }
    var presentation: CarPresentation { CarPresentation(phase: phase) }
    var captureActive: Bool { [.recording, .paused, .awaitingDiscardConfirmation].contains(phase) }
    /// The real car scene attempts the flow on connection. This prototype has no
    /// verified native recording adapter, entitlement or speech engine, so it denies.
    func attemptCarConnection() {
        let unconfigured = CarVoiceCapability(categoryApproved: false, supportedSurfaceActive: true,
            microphoneGranted: false, audioFocusGranted: false, routeAvailable: false,
            offlineCommandsReady: false, offlinePromptsReady: false)
        Task {
            let status = await coordinator.start(capability: unconfigured)
            phase = status.phase; changed?()
        }
    }
    func start() {
        guard fixtureMode, !busy else { return }
        phase = .greeting; busy = true; changed?()
        Task {
            let status = await coordinator.start(capability: CarVoiceCapability(categoryApproved: true, supportedSurfaceActive: true,
                microphoneGranted: true, audioFocusGranted: true, routeAvailable: true, offlineCommandsReady: true, offlinePromptsReady: true))
            phase = status.phase; busy = false; changed?()
        }
    }
    func command(_ command: CarVoiceCommand) {
        guard fixtureMode, !busy else { return }
        busy = true
        if command == .stop { phase = .saving; changed?() }
        Task { let status = await coordinator.handle(command); phase = status.phase; busy = false; changed?() }
    }
}

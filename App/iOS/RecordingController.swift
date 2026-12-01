import AVFoundation
import SwiftUI
import OSLog

/// Phone voice capture: tap to record, Pause/Resume, paused playback, confirmed Delete, Save.
///
/// Each stretch between pauses is recorded to its own part and stopped (closed) on Pause, because
/// `AVAudioRecorder.stop()` is the documented point at which the file is completed. That makes the
/// audio recorded so far playable while paused. Save joins the parts into the one original file.
///
/// Recording continues when the app goes to the background or the phone locks (audio background
/// mode). Real interruptions — a call, Siri, the microphone route going away, the audio system
/// resetting — still stop and save what was recorded, as before.
@MainActor
final class RecordingController: NSObject, ObservableObject, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    enum Phase: Equatable { case ready, requesting, recording, paused, saving, review, discarding, problem }

    static let limit: Double = 600

    @Published private(set) var phase: Phase
    @Published private(set) var draft: AudioDraft?
    @Published var title: String
    @Published private(set) var elapsed: Double = 0
    @Published private(set) var levels: [Float] = []
    @Published private(set) var message: String?
    /// Shown after the panel closes, e.g. when an interruption saved the recording. It goes away by
    /// itself `noticeDismissDelay` seconds after the interruption is over and Jot is on screen.
    @Published var notice: String? { didSet { armNoticeDismissal() } }
    var noticeDismissDelay: Double = 10
    private var interruptionInProgress = false { didSet { armNoticeDismissal() } }
    private var noticeTask: Task<Void, Never>?
    @Published private(set) var previewReady = false
    @Published private(set) var previewPlaying = false
    @Published private(set) var lastSavedNoteID: UUID?

    private unowned let store: LibraryStore
    let isFixture: Bool
    private let sessionOwner = UUID()
    private var recorder: AVAudioRecorder?
    private var partURL: URL?
    private var partStartedAt: Date?
    private var accumulated: Double = 0
    private var timer: Timer?
    private var previewURL: URL?
    private var previewPlayer: AVAudioPlayer?
    private var previewTask: Task<Void, Never>?
    private var fixtureTick = 0
    private var observers: [NSObjectProtocol] = []

    var vault: AudioVault? { store.audioVault }
    /// True while the recording panel replaces the capture bar.
    var isActive: Bool { phase != .ready }
    var isBusy: Bool { phase == .requesting || phase == .saving || phase == .discarding || isResuming }
    /// True while Resume is reopening the microphone. Save and Delete wait for it, so they can
    /// never leave the microphone on with no recording behind it.
    @Published private(set) var isResuming = false
    #if DEBUG
    /// Test hook: holds Resume open, as a slow microphone start would.
    var resumeDelayForTesting: Double?
    #endif
    var isCapturing: Bool { phase == .recording || phase == .paused }
    var previewTime: Double { previewPlayer?.currentTime ?? 0 }

    init(store: LibraryStore, recovery: AudioDraft? = nil, fixture: Bool? = nil) {
        self.store = store
        #if DEBUG
        isFixture = fixture ?? AudioTestSupport.enabled
        #else
        isFixture = false
        #endif
        draft = recovery
        title = recovery?.title ?? ""
        phase = recovery == nil ? .ready : (recovery?.asset == nil ? .problem : .review)
        if let asset = recovery?.asset { elapsed = asset.duration }
        if recovery != nil && recovery?.asset == nil { message = AudioCaptureError.invalidRecording.localizedDescription }
        super.init()
        observeSession()
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    // MARK: Record

    func start() async {
        guard phase == .ready, let vault else { return }
        phase = .requesting
        message = nil
        notice = nil
        var step = "request microphone access"
        do {
            #if DEBUG
            if AudioTestSupport.denied { throw AudioCaptureError.permissionDenied }
            #endif
            if !isFixture {
                guard await AVAudioApplication.requestRecordPermission() else { throw AudioCaptureError.permissionDenied }
            }
            // The permission prompt may briefly leave the app inactive. Recording is only ever
            // started by a tap in the foreground; it then continues in the background.
            step = "return to the foreground"
            while UIApplication.shared.applicationState == .inactive {
                try await Task.sleep(for: .milliseconds(100))
            }
            guard UIApplication.shared.applicationState == .active else { throw AudioCaptureError.recordingFailed }
            if !isFixture {
                step = "activate microphone input"
                _ = try await AudioSessionControl.shared.activateRecording(owner: sessionOwner)
            }
            step = "create the local recording"
            let draft = try await vault.begin()
            self.draft = draft
            store.activeRecordingIDs.insert(draft.id)
            // Automatic transcription yields to recording (no new pass starts while a recording is
            // active, and one in progress is cancelled); it is tried again later.
            await store.yieldAutomaticTranscription()
            accumulated = 0
            elapsed = 0
            levels = []
            step = "start microphone capture"
            try await startPart()
            phase = .recording
            startTimer()
        } catch {
            stopPart()
            if !isFixture { await AudioSessionControl.shared.end(owner: sessionOwner) }
            // Nothing was recorded. Remove only this attempt's own empty staging files.
            if let draft {
                do { try await store.discardRecording(draft); self.draft = nil }
                catch { /* Keep the journal for recovery if cleanup fails. */ }
                store.activeRecordingIDs.remove(draft.id)
            }
            phase = draft == nil ? .ready : .problem
            let cause = error as NSError
            Logger(subsystem: "local.mybrainapp.preview", category: "Recording").error("Startup failed at \(step, privacy: .public): \(cause.domain, privacy: .public) \(cause.code)")
            if let known = error as? AudioCaptureError, known != .recordingFailed {
                message = known.errorDescription
            } else {
                message = "Couldn’t " + step + ". " + cause.localizedDescription
            }
            // With no draft the panel closes, so show the reason under the capture bar instead.
            if phase == .ready { notice = message; message = nil }
        }
    }

    /// Pause is instant: the current part is stopped and closed, then playback of everything so far
    /// is prepared in the background.
    func pause() {
        guard phase == .recording else { return }
        stopPart()
        phase = .paused
        message = nil
        preparePreview()
    }

    func resume() async {
        guard phase == .paused, !isResuming else { return }
        guard accumulated < Self.limit - 0.5 else {
            message = "This recording has reached the ten-minute limit. Save it, or delete it."
            return
        }
        stopPreview()
        isResuming = true
        defer { isResuming = false }
        #if DEBUG
        if let delay = resumeDelayForTesting { try? await Task.sleep(for: .seconds(delay)) }
        #endif
        do {
            if !isFixture { _ = try await AudioSessionControl.shared.activateRecording(owner: sessionOwner) }
            try await startPart()
            phase = .recording
            message = nil
        } catch {
            message = "Couldn’t continue recording. Your audio so far is kept. Save it, or try Resume again."
        }
    }

    /// The record control becomes Save once recording has started.
    func save() async {
        guard let draft, let vault, !isResuming, phase == .recording || phase == .paused || phase == .review else { return }
        // Ending the audio session below means a save in the background (after a call, say) is no
        // longer kept alive by audio; ask iOS for time to finish encoding and committing the note.
        let background = UIApplication.shared.beginBackgroundTask(withName: "Save voice note")
        defer { if background != .invalid { UIApplication.shared.endBackgroundTask(background) } }
        if phase == .recording { stopPart() }
        phase = .saving
        message = nil
        stopPreview()
        stopTimer()
        if !isFixture { await AudioSessionControl.shared.end(owner: sessionOwner) }
        let finished: AudioDraft
        do {
            finished = try await vault.finish(draft)
            self.draft = finished
        } catch {
            // Every recorded part is still on disk (for example the iPhone ran out of space while
            // encoding). Save tries again.
            phase = .review
            message = "Couldn’t finish saving this recording. Your audio is kept. If your iPhone is low on space, free some up, then tap Save to try again."
            return
        }
        do {
            try await store.saveRecording(finished, title: title)
            lastSavedNoteID = finished.noteID
            reset()
            // A part that could not be read was kept aside: say so now, not only on a later launch.
            if let kept = try? await vault.unreportedKeptParts(noteID: finished.noteID), !kept.isEmpty {
                notice = "Saved. Part of this recording could not be read, so the note is shorter than the recording. That part has been kept in Jot’s private files."
                try? await vault.markKeptPartsReported(kept)
            }
        } catch {
            phase = .review
            message = "Your recording could not be saved. The audio is kept. Tap Save to try again."
        }
    }

    /// Called only after the person confirms. Saved notes are never touched.
    func discard() async -> Bool {
        guard let draft, !isBusy else { return draft == nil }
        if phase == .recording { stopPart() }
        let previous: Phase = phase == .recording ? .paused : phase
        phase = .discarding
        stopPreview()
        do {
            try await store.discardRecording(draft)
            stopTimer()
            if !isFixture { await AudioSessionControl.shared.end(owner: sessionOwner) }
            reset()
            // An automatic transcription that gave way to this recording can run again.
            store.scheduleAutomaticTranscription(after: 2)
            return true
        } catch {
            phase = previous
            message = (error as? LocalizedError)?.errorDescription ?? AudioCaptureError.unavailable.localizedDescription
            return false
        }
    }

    func persistTitle() async {
        guard let draft, let vault, !isBusy else { return }
        do { try await vault.updateTitle(draft, title: title) }
        catch { message = "The title could not be kept yet. Your recording files are still here. Try Save again." }
    }

    func retryOpening() async {
        guard let draft, let vault, phase == .problem else { return }
        do {
            let ready = try await vault.finish(draft)
            self.draft = ready
            elapsed = ready.asset?.duration ?? elapsed
            message = nil
            phase = .review
        } catch { message = AudioCaptureError.invalidRecording.localizedDescription }
    }

    /// Playback of a recording waiting to be saved (after a failed save or on recovery).
    func reviewURL() async throws -> URL {
        guard let draft, let vault else { throw AudioCaptureError.invalidRecording }
        return try await vault.previewURL(draft)
    }

    // MARK: Paused playback

    func togglePreview() {
        guard phase == .paused, let previewURL else { return }
        if previewPlaying { stopPreview(keepFile: true); return }
        do {
            // Plays inside the existing recording session, so Resume needs no session change.
            let player = try AVAudioPlayer(contentsOf: previewURL)
            player.delegate = self
            guard player.prepareToPlay(), player.play() else { throw AudioCaptureError.invalidRecording }
            previewPlayer = player
            previewPlaying = true
        } catch {
            message = "Playback could not start. Your recording is kept; you can Resume or Save."
        }
    }

    private func preparePreview() {
        guard let draft, let vault else { return }
        previewReady = false
        previewTask?.cancel()
        previewTask = Task { [weak self] in
            do {
                let url = try await vault.pausedPreviewURL(draft)
                guard let self, !Task.isCancelled, self.phase == .paused, self.draft?.id == draft.id else { return }
                self.previewURL = url
                self.previewReady = true
            } catch {
                guard let self, !Task.isCancelled, self.phase == .paused else { return }
                self.message = "This paused audio can’t be played yet. Your recording is kept; you can Resume or Save."
            }
        }
    }

    private func stopPreview(keepFile: Bool = false) {
        previewPlayer?.stop()
        previewPlayer = nil
        previewPlaying = false
        if !keepFile {
            previewTask?.cancel()
            previewTask = nil
            previewURL = nil
            previewReady = false
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let identity = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, let current = self.previewPlayer, ObjectIdentifier(current) == identity else { return }
            self.stopPreview(keepFile: true)
        }
    }

    // MARK: Parts

    private func startPart() async throws {
        guard let draft, let vault else { throw AudioCaptureError.recordingFailed }
        let url = try await vault.nextPartURL(draft)
        if !isFixture {
            let sessionRate = AVAudioSession.sharedInstance().sampleRate
            let rate = sessionRate > 0 ? sessionRate : 48000
            let recorder = try AVAudioRecorder(url: url, settings: AudioVault.partSettings(rate: rate))
            recorder.delegate = self
            recorder.isMeteringEnabled = true
            guard recorder.prepareToRecord() else {
                #if targetEnvironment(simulator)
                throw AudioCaptureError.simulatorInputPreparation
                #else
                throw AudioCaptureError.recordingFailed
                #endif
            }
            // Readable while the phone is locked, so recording continues on the lock screen.
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
            guard recorder.record(forDuration: Self.limit - accumulated) else {
                try? FileManager.default.removeItem(at: url)
                throw AudioCaptureError.recordingFailed
            }
            self.recorder = recorder
        }
        partURL = url
        partStartedAt = .now
    }

    /// Stops and closes the current part, so it is a complete file on disk.
    private func stopPart() {
        guard let startedAt = partStartedAt else { return }
        var duration = Date.now.timeIntervalSince(startedAt)
        if let recorder {
            if recorder.isRecording { duration = recorder.currentTime }
            recorder.delegate = nil
            recorder.stop()
        }
        recorder = nil
        #if DEBUG
        if isFixture, let partURL { try? AudioTestSupport.writeFixture(to: partURL, duration: max(duration, 0.25)) }
        #endif
        accumulated = min(Self.limit, accumulated + duration)
        elapsed = accumulated
        partStartedAt = nil
        partURL = nil
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard phase == .recording, let startedAt = partStartedAt else { return }
        let current = recorder?.isRecording == true ? recorder!.currentTime : Date.now.timeIntervalSince(startedAt)
        elapsed = accumulated + current
        let level: Float
        if let recorder {
            recorder.updateMeters()
            level = min(1, max(0, (recorder.averagePower(forChannel: 0) + 55) / 55))
        } else if isFixture {
            fixtureTick += 1
            level = Float(0.15 + 0.7 * (sin(Double(fixtureTick) * 0.7) + 1) / 2)
        } else { level = 0 }
        levels.append(level)
        if levels.count > 120 { levels.removeFirst(levels.count - 120) }
        if isFixture, elapsed >= Self.limit { Task { await protectiveSave("The ten-minute limit was reached, so your recording was saved.") } }
    }

    private func reset() {
        if let draft { store.activeRecordingIDs.remove(draft.id) }
        draft = nil
        title = ""
        elapsed = 0
        accumulated = 0
        levels = []
        message = nil
        phase = .ready
    }

    // MARK: Interruptions

    /// The existing protection: a real interruption ends capture and saves what was recorded.
    /// A paused recording is already complete on disk and simply stays paused.
    func protectiveSave(_ reason: String) async {
        stopPreview(keepFile: true)
        guard phase == .recording else { return }
        await save()
        if phase == .ready {
            notice = reason + (notice.map { " " + $0 } ?? "")
        } else if message != nil {
            message = reason + " " + (message ?? "")
        }
    }

    private func armNoticeDismissal() {
        noticeTask?.cancel(); noticeTask = nil
        guard notice != nil, !interruptionInProgress, UIApplication.shared.applicationState == .active else { return }
        let delay = noticeDismissDelay
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }

    private func observeSession() {
        let center = NotificationCenter.default
        func on(_ name: Notification.Name, _ handler: @escaping @MainActor (Notification) -> Void) {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { note in
                MainActor.assumeIsolated { handler(note) }
            })
        }
        on(AVAudioSession.interruptionNotification) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
            guard raw == AVAudioSession.InterruptionType.began.rawValue else {
                self?.interruptionInProgress = false // The call or Siri has ended.
                return
            }
            self?.interruptionInProgress = true
            Task { await self?.protectiveSave("Recording stopped because of an interruption, such as a call. What you recorded was saved as a voice note.") }
        }
        if #available(iOS 27.0, *) {
            on(AVAudioSession.didBecomeInactiveNotification) { [weak self] note in
                guard let context = note.userInfo?[AVAudioSession.deactivationContextKey] as? AVAudioSession.DeactivationContext,
                      context.source == .system else { return }
                self?.interruptionInProgress = true
                Task { await self?.protectiveSave("Recording stopped because of an interruption, such as a call. What you recorded was saved as a voice note.") }
            }
        }
        on(AVAudioSession.routeChangeNotification) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  raw == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
            Task { await self?.protectiveSave("Recording stopped because the microphone was disconnected. What you recorded was saved as a voice note.") }
        }
        // The dismissal countdown only runs while the message can be read. Coming back to Jot also
        // counts as the interruption being over, in case the system sends no end notice.
        on(UIApplication.didBecomeActiveNotification) { [weak self] _ in
            self?.interruptionInProgress = false
            self?.armNoticeDismissal()
        }
        on(UIApplication.willResignActiveNotification) { [weak self] _ in
            self?.noticeTask?.cancel(); self?.noticeTask = nil
        }
        on(AVAudioSession.mediaServicesWereResetNotification) { [weak self] _ in
            Task { await self?.protectiveSave("Recording stopped because the iPhone’s audio system restarted. What you recorded was saved as a voice note.") }
        }
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        // Only reached when the system or the ten-minute limit stopped the recorder; our own
        // stops detach the delegate first.
        Task { @MainActor [weak self] in
            await self?.protectiveSave(flag ? "The ten-minute limit was reached, so your recording was saved."
                                            : "Recording was interrupted. What you recorded was saved as a voice note.")
        }
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        Task { @MainActor [weak self] in
            await self?.protectiveSave("Recording was interrupted. What you recorded was saved as a voice note.")
        }
    }
}

#if DEBUG
/// Fixture/denial hooks only operate with an explicit isolated UI-test store.
enum AudioTestSupport {
    private static var isolated: Bool {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "--ui-test-store"), args.indices.contains(i + 1) else { return false }
        return UUID(uuidString: args[i + 1]) != nil
    }
    static var enabled: Bool { isolated && ProcessInfo.processInfo.arguments.contains("--audio-test-fixture") }
    static var denied: Bool { isolated && ProcessInfo.processInfo.arguments.contains("--audio-test-denied") }
    /// Generated tone standing in for microphone audio. Never real speech.
    static func writeFixture(to url: URL, duration: Double = 2, frequency: Double = 440) throws {
        try autoreleasepool {
            let file = try AVAudioFile(forWriting: url, settings: url.pathExtension == "caf"
                ? AudioVault.partSettings(rate: 48000) : AudioVault.savedSettings(rate: 48000))
            let frames = AVAudioFrameCount(max(12000, Int(duration * 48000)))
            guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames),
                  let samples = buffer.floatChannelData?[0] else { throw AudioCaptureError.invalidRecording }
            buffer.frameLength = frames
            for i in 0..<Int(frames) { samples[i] = Float(sin(Double(i) * 2 * .pi * frequency / 48000)) * 0.05 }
            try file.write(from: buffer)
            file.close()
        }
    }
}
#endif

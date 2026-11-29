import Foundation
import AVFoundation

private enum FixtureError: Error { case start, stop, save }
private actor FixtureBackend: CarVoiceBackend {
    let root: URL
    let audio: Data
    var starts = 0, stops = 0, saves = 0
    var active: UUID?
    var receipts: [UUID: CarVoiceReceipt] = [:]
    var failStart = false, failStop = false, failSave = false, failAfterCommit = false, wrongReceipt = false
    var startDelay = false, saveDelay = false, greetingDelay = false
    var prompts: [CarVoicePrompt] = []
    var pauses = 0, resumes = 0, discards = 0
    var paused: UUID?
    init(root: URL, audio: Data) { self.root = root; self.audio = audio }
    func configure(_ failure: String) {
        if failure == "start" { failStart = true }
        if failure == "stop" { failStop = true }
        if failure == "save" { failSave = true }
        if failure == "afterCommit" { failAfterCommit = true }
        if failure == "wrongReceipt" { wrongReceipt = true }
        if failure == "startDelay" { startDelay = true }
        if failure == "saveDelay" { saveDelay = true }
        if failure == "greetingDelay" { greetingDelay = true }
    }
    func prompt(_ prompt: CarVoicePrompt) async throws {
        guard active == nil else { throw FixtureError.start }
        prompts.append(prompt)
        if greetingDelay { try await Task.sleep(for: .milliseconds(100)) }
    }
    func pause(captureID: UUID) async throws {
        guard active == captureID else { throw FixtureError.stop }
        pauses += 1; paused = captureID; active = nil
    }
    func resume(captureID: UUID) async throws {
        guard paused == captureID else { throw FixtureError.start }
        resumes += 1; active = captureID; paused = nil
    }
    func discard(captureID: UUID) async throws {
        guard receipts[captureID] == nil, active == nil else { throw FixtureError.save }
        discards += 1; paused = nil
        try FileManager.default.removeItem(at: root.appendingPathComponent(captureID.uuidString + ".wav"))
    }
    func detailCounts() -> [Int] { [prompts.count, pauses, resumes, discards] }
    func start(captureID: UUID) async throws {
        starts += 1
        if startDelay { try await Task.sleep(for: .milliseconds(100)) }
        if failStart { throw FixtureError.start }
        guard active == nil else { throw FixtureError.start }
        try audio.write(to: root.appendingPathComponent(captureID.uuidString + ".wav"), options: .withoutOverwriting)
        active = captureID
    }
    func stop(captureID: UUID) async throws {
        stops += 1
        if active == captureID { active = nil }
        if paused == captureID { paused = nil }
        if failStop { failStop = false; throw FixtureError.stop }
    }
    func save(captureID: UUID) async throws -> CarVoiceReceipt {
        saves += 1
        if saveDelay { try await Task.sleep(for: .milliseconds(100)) }
        if failSave { failSave = false; throw FixtureError.save }
        guard active == nil, try Data(contentsOf: root.appendingPathComponent(captureID.uuidString + ".wav")) == audio else { throw FixtureError.save }
        if let receipt = receipts[captureID] { return receipt }
        let receipt = CarVoiceReceipt(captureID: wrongReceipt ? UUID() : captureID, noteID: UUID())
        receipts[captureID] = receipt
        if failAfterCommit { failAfterCommit = false; throw FixtureError.save }
        return receipt
    }
    func counts() -> [Int] { [starts, stops, saves, receipts.count, active == nil ? 0 : 1] }
}

@main struct CarVoiceCaptureChecks {
    static let ready = CarVoiceCapability(categoryApproved: true, supportedSurfaceActive: true,
                                          microphoneGranted: true, audioFocusGranted: true, routeAvailable: true, offlineCommandsReady: true, offlinePromptsReady: true)
    static func require(_ condition: @autoclosure () throws -> Bool, _ label: String) throws {
        if try !condition() { throw NSError(domain: label, code: 1) }
    }
    static func main() async throws {
        let root = URL(fileURLWithPath: "/private/tmp").appendingPathComponent("JotCarVoiceChecks-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let fixture = root.appendingPathComponent("fixture.wav")
        let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1600)!
        buffer.frameLength = 1600
        for i in 0..<1600 { buffer.int16ChannelData![0][i] = Int16(sin(Double(i) * 0.17) * 4000) }
        do { let file = try AVAudioFile(forWriting: fixture, settings: format.settings, commonFormat: .pcmFormatInt16, interleaved: true); try file.write(from: buffer) }
        let audio = try Data(contentsOf: fixture)
        var passed = 0
        func test(_ name: String, _ body: () async throws -> Void) async throws {
            try await body(); passed += 1; print("PASS \(name)")
        }
        func setup() throws -> (CarVoiceCaptureCoordinator, FixtureBackend, URL) {
            let directory = root.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let backend = FixtureBackend(root: directory, audio: audio)
            return (CarVoiceCaptureCoordinator(backend: backend), backend, directory)
        }
        for gate in 0..<7 {
            try await test("Capability gate \(gate) denies before microphone/backend activity") {
                let (coordinator, backend, directory) = try setup()
                var blocked = ready
                if gate == 0 { blocked.categoryApproved = false }
                if gate == 1 { blocked.supportedSurfaceActive = false }
                if gate == 2 { blocked.microphoneGranted = false }
                if gate == 3 { blocked.audioFocusGranted = false }
                if gate == 4 { blocked.routeAvailable = false }
                if gate == 5 { blocked.offlineCommandsReady = false }
                if gate == 6 { blocked.offlinePromptsReady = false }
                let status = await coordinator.start(capability: blocked), counts = await backend.counts()
                try require(status.phase == .blocked && status.captureID == nil && counts == [0,0,0,0,0], "blocked gate")
                try require(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty, "no audio file")
            }
        }
        try await test("Voice start-stop-save retains exact synthetic audio and one note receipt") {
            let (coordinator, backend, directory) = try setup()
            let start = await coordinator.start(capability: ready)
            try require(start.phase == .recording, "recording")
            let end = await coordinator.stopAndSave(), counts = await backend.counts()
            try require(end.phase == .saved && end.receipt?.captureID == start.captureID && counts == [1,1,1,1,0], "one saved receipt")
            let saved = directory.appendingPathComponent(start.captureID!.uuidString + ".wav")
            try require(try Data(contentsOf: saved) == audio, "original bytes")
            let decoded = try AVAudioFile(forReading: saved)
            try require(decoded.length == 1600 && decoded.fileFormat.sampleRate == 16_000, "native decode")
        }
        try await test("Repeated start and repeated Stop/Save do not duplicate sessions") {
            let (coordinator, backend, _) = try setup()
            let first = await coordinator.start(capability: ready), second = await coordinator.start(capability: ready)
            try require(first.captureID == second.captureID, "same active ID")
            let a = await coordinator.stopAndSave(), b = await coordinator.stopAndSave(), counts = await backend.counts()
            try require(a.receipt == b.receipt && counts == [1,1,1,1,0], "idempotent completion")
        }
        try await test("Save failure retains original and retry creates one note") {
            let (coordinator, backend, directory) = try setup()
            await backend.configure("save")
            let start = await coordinator.start(capability: ready)
            let failed = await coordinator.stopAndSave()
            try require(failed.phase == .saveFailed && failed.receipt == nil, "no false success")
            try require(try Data(contentsOf: directory.appendingPathComponent(start.captureID!.uuidString + ".wav")) == audio, "audio retained")
            let retried = await coordinator.retrySave(), counts = await backend.counts()
            try require(retried.phase == .saved && counts == [1,1,2,1,0], "one note on retry")
        }
        try await test("Failed response after backend commit replays stable capture identity") {
            let (coordinator, backend, _) = try setup()
            await backend.configure("afterCommit")
            _ = await coordinator.start(capability: ready)
            let failed = await coordinator.stopAndSave(), retried = await coordinator.retrySave(), counts = await backend.counts()
            try require(failed.phase == .saveFailed && retried.phase == .saved && counts[3] == 1, "idempotent backend contract")
        }
        try await test("Interrupt while recording stops microphone and saves local audio") {
            let (coordinator, backend, _) = try setup()
            _ = await coordinator.start(capability: ready)
            let end = await coordinator.interrupt(), counts = await backend.counts()
            try require(end.phase == .saved && counts == [1,1,1,1,0], "interruption completes")
        }
        try await test("Capability revocation stops an active session without starting another") {
            let (coordinator, backend, _) = try setup()
            _ = await coordinator.start(capability: ready)
            var blocked = ready; blocked.categoryApproved = false
            let end = await coordinator.start(capability: blocked), counts = await backend.counts()
            try require(end.phase == .saved && counts == [1,1,1,1,0], "revoke stops")
        }
        try await test("Stop requested during asynchronous start is not lost") {
            let (coordinator, backend, _) = try setup()
            await backend.configure("startDelay")
            let task = Task { await coordinator.start(capability: ready) }
            try await Task.sleep(for: .milliseconds(10))
            _ = await coordinator.stopAndSave()
            let end = await task.value, counts = await backend.counts()
            try require(end.phase == .saved && counts == [1,1,1,1,0], "late start stopped")
        }
        try await test("Concurrent repeated invocation during start uses one capture") {
            let (coordinator, backend, _) = try setup()
            await backend.configure("startDelay")
            let task = Task { await coordinator.start(capability: ready) }
            try await Task.sleep(for: .milliseconds(10))
            let pending = await coordinator.start(capability: ready), started = await task.value
            try require(pending.phase == .starting && pending.captureID == started.captureID, "one pending capture")
            _ = await coordinator.stopAndSave()
            let counts = await backend.counts(); try require(counts == [1,1,1,1,0], "no concurrent duplicate")
        }
        try await test("Repeated completion while save is awaiting does not save twice") {
            let (coordinator, backend, _) = try setup()
            await backend.configure("saveDelay"); _ = await coordinator.start(capability: ready)
            let task = Task { await coordinator.stopAndSave() }
            try await Task.sleep(for: .milliseconds(10))
            let pending = await coordinator.stopAndSave(), end = await task.value, counts = await backend.counts()
            try require(pending.phase == .saving && end.phase == .saved && counts == [1,1,1,1,0], "no duplicated save")
        }
        try await test("Start failure releases backend and never says saved") {
            let (coordinator, backend, _) = try setup(); await backend.configure("start")
            let failed = await coordinator.start(capability: ready), counts = await backend.counts()
            try require(failed.phase == .stoppedWithError && failed.receipt == nil && counts[4] == 0, "start failure")
        }
        try await test("Stop finalization failure never acknowledges a saved note") {
            let (coordinator, backend, _) = try setup(); await backend.configure("stop")
            _ = await coordinator.start(capability: ready)
            let failed = await coordinator.stopAndSave(), counts = await backend.counts()
            try require(failed.phase == .stoppedWithError && counts == [1,1,0,0,0], "stop failure")
        }
        try await test("Wrong capture receipt refuses success") {
            let (coordinator, backend, _) = try setup(); await backend.configure("wrongReceipt")
            _ = await coordinator.start(capability: ready)
            let failed = await coordinator.stopAndSave(); try require(failed.phase == .saveFailed && failed.receipt == nil, "receipt identity")
        }
        try await test("Stop before start is harmless; a saved session permits a fresh capture") {
            let (coordinator, backend, _) = try setup(); let idle = await coordinator.stopAndSave()
            try require(idle.phase == .idle, "idle")
            let first = await coordinator.start(capability: ready); _ = await coordinator.stopAndSave()
            let second = await coordinator.start(capability: ready); _ = await coordinator.stopAndSave()
            let counts = await backend.counts(); try require(first.captureID != second.captureID && counts == [2,2,2,2,0], "next note")
        }
        try await test("Greeting finishes before recording and Stop during greeting never starts capture") {
            let (coordinator, backend, _) = try setup(); await backend.configure("greetingDelay")
            let task = Task { await coordinator.start(capability: ready) }
            try await Task.sleep(for: .milliseconds(10))
            _ = await coordinator.stopAndSave()
            let end = await task.value, counts = await backend.counts(), details = await backend.detailCounts()
            try require(end.phase == .idle && counts == [0,0,0,0,0] && details[0] == 1, "stop greeting")
        }
        try await test("Pause and Resume have no confirmation; Stop while paused saves immediately") {
            let (coordinator, backend, _) = try setup(); _ = await coordinator.start(capability: ready)
            let paused = await coordinator.handle(.pause), resumed = await coordinator.handle(.resume)
            _ = await coordinator.handle(.pause)
            let stopped = await coordinator.handle(.stop), details = await backend.detailCounts()
            try require(paused.phase == .paused && resumed.phase == .recording && stopped.phase == .saved, "pause/resume/stop")
            try require(details == [1,2,1,0], "only greeting prompt")
        }
        try await test("Discard requires confirmation and cancel/silence retains audio") {
            let (coordinator, backend, directory) = try setup(); let start = await coordinator.start(capability: ready)
            _ = await coordinator.handle(.confirmDiscard)
            let requested = await coordinator.handle(.discard)
            try require(requested.phase == .awaitingDiscardConfirmation, "confirmation state")
            try require(FileManager.default.fileExists(atPath: directory.appendingPathComponent(start.captureID!.uuidString + ".wav").path), "retained before confirmation")
            let cancelled = await coordinator.handle(.cancelDiscard), details = await backend.detailCounts()
            try require(cancelled.phase == .recording && details == [2,1,1,0], "safe cancellation resumes")
            _ = await coordinator.handle(.stop)
        }
        try await test("Confirmed Discard affects only current unsaved capture") {
            let (coordinator, backend, directory) = try setup(); let first = await coordinator.start(capability: ready)
            _ = await coordinator.handle(.stop)
            _ = await coordinator.handle(.discard); _ = await coordinator.handle(.confirmDiscard)
            try require(FileManager.default.fileExists(atPath: directory.appendingPathComponent(first.captureID!.uuidString + ".wav").path), "saved original not discarded")
            let next = await coordinator.start(capability: ready); _ = await coordinator.handle(.discard)
            let discarded = await coordinator.handle(.confirmDiscard), details = await backend.detailCounts()
            try require(discarded.phase == .discarded && details[3] == 1, "confirmed once")
            try require(!FileManager.default.fileExists(atPath: directory.appendingPathComponent(next.captureID!.uuidString + ".wav").path), "only draft removed")
        }
        try await test("Stop during discard confirmation saves without a second confirmation") {
            let (coordinator, backend, _) = try setup(); _ = await coordinator.start(capability: ready)
            _ = await coordinator.handle(.discard)
            let end = await coordinator.handle(.stop), details = await backend.detailCounts()
            try require(end.phase == .saved && details[3] == 0, "stop wins over discard prompt")
        }
        print("RESULT: \(passed) passed, 0 failed; synthetic microphone backend only")
    }
}

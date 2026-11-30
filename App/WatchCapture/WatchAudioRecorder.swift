import AVFoundation
import Foundation

/// The audio source behind the Watch Record screen. Writes into a file the store chose.
protocol WatchAudioRecording: AnyObject {
    /// Seconds of audio captured so far (excluding paused time).
    var elapsed: TimeInterval { get }
    func start(writingTo url: URL) throws
    func pause()
    func resume() throws
    /// Stops and closes the file so the store can finish it.
    func stop()
    /// Called when recording ends without `stop()` (the system ended it, or the disk is full).
    /// What was written stays in the file. Called on the main thread.
    var onUnexpectedStop: (() -> Void)? { get set }
}

enum WatchRecorderError: Error {
    case microphoneUnavailable
    case couldNotStart
    /// The recorder already ended; starting it again would replace the file, so it is refused.
    case alreadyFinished
}

/// Microphone recorder. Records 16 kHz mono 16-bit PCM into CAF, see `WatchAudioFormat`.
final class MicrophoneWatchRecorder: NSObject, WatchAudioRecording, AVAudioRecorderDelegate {
    private var recorder: AVAudioRecorder?
    private var lastElapsed: TimeInterval = 0
    private var stopping = false
    private var finished = false
    var onUnexpectedStop: (() -> Void)?

    /// Freezes at the last value once recording ends, instead of dropping to zero.
    var elapsed: TimeInterval {
        if let recorder, !finished { lastElapsed = max(lastElapsed, recorder.currentTime) }
        return lastElapsed
    }

    static func settings() -> [String: Any] {
        [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: WatchAudioFormat.sampleRate,
            AVNumberOfChannelsKey: WatchAudioFormat.channels,
            AVLinearPCMBitDepthKey: WatchAudioFormat.bitsPerChannel,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
    }

    func start(writingTo url: URL) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .default)
        // Activated while the app is in front: Apple's rule for recording to continue in the background.
        try session.setActive(true)
        let recorder = try AVAudioRecorder(url: url, settings: Self.settings())
        recorder.delegate = self
        guard recorder.record() else { throw WatchRecorderError.couldNotStart }
        self.recorder = recorder
    }

    func pause() {
        _ = elapsed
        recorder?.pause()
    }

    func resume() throws {
        guard let recorder else { throw WatchRecorderError.couldNotStart }
        // After a finished recording, record() would start a new, empty file over the old one.
        guard !finished else { throw WatchRecorderError.alreadyFinished }
        // An interruption (call, alarm, Siri) may have deactivated the session.
        try AVAudioSession.sharedInstance().setActive(true)
        guard recorder.record() else { throw WatchRecorderError.couldNotStart }
    }

    func stop() {
        stopping = true
        _ = elapsed
        recorder?.stop()
        recorder = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: AVAudioRecorderDelegate

    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        endedUnexpectedly()
    }

    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        endedUnexpectedly()
    }

    private func endedUnexpectedly() {
        DispatchQueue.main.async { [self] in
            guard !stopping, !finished else { return }
            _ = elapsed
            finished = true
            onUnexpectedStop?()
        }
    }
}

/// Writes a generated tone instead of using the microphone. Used by automated tests and the Simulator
/// (launch argument `-JotWatchSyntheticAudio`). Writes progressively, so a killed app leaves a real
/// unfinished file for recovery to rescue.
final class SyntheticWatchRecorder: WatchAudioRecording {
    private var file: AVAudioFile?
    private var timer: Timer?
    private var framesWritten: AVAudioFramePosition = 0
    private var paused = false
    private let chunkSeconds = 0.1
    private var finished = false
    var onUnexpectedStop: (() -> Void)?

    var elapsed: TimeInterval { Double(framesWritten) / WatchAudioFormat.sampleRate }

    func start(writingTo url: URL) throws {
        file = try AVAudioFile(forWriting: url, settings: MicrophoneWatchRecorder.settings(),
                               commonFormat: .pcmFormatFloat32, interleaved: false)
        paused = false
        let timer = Timer(timeInterval: chunkSeconds, repeats: true) { [weak self] _ in self?.writeChunk() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func pause() { paused = true }
    func resume() throws {
        guard !finished else { throw WatchRecorderError.alreadyFinished }
        paused = false
    }

    /// Ends the recording as the system would (call ended it, disk full). Test hook; keeps the file.
    func simulateUnexpectedStop() {
        timer?.invalidate()
        timer = nil
        file = nil
        finished = true
        onUnexpectedStop?()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        file = nil // Closing the AVAudioFile finalizes the header.
    }

    /// Writes `seconds` of tone immediately. Lets tests produce audio without waiting on a timer.
    func write(seconds: TimeInterval) {
        let frames = AVAudioFrameCount(seconds * WatchAudioFormat.sampleRate)
        guard let file, frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames) else { return }
        buffer.frameLength = frames
        let samples = buffer.floatChannelData![0]
        for index in 0..<Int(frames) {
            let t = Double(framesWritten + AVAudioFramePosition(index)) / WatchAudioFormat.sampleRate
            samples[index] = Float(sin(2 * .pi * 440 * t) * 0.25)
        }
        do {
            try file.write(from: buffer)
            framesWritten += AVAudioFramePosition(frames)
        } catch {}
    }

    private func writeChunk() {
        guard !paused else { return }
        write(seconds: chunkSeconds)
    }
}

import Foundation

/// Navigation only: this state never starts, pauses or saves microphone capture.
struct VoiceCaptureNavigation {
    struct Request: Equatable {
        let id: UUID
        let createdAt: Date
    }
    enum Delivery: Equatable { case waiting, showRecorder, keepRecorder, expired }
    private(set) var pending: Request?
    let lifetime: TimeInterval = 30

    mutating func request(now: Date = Date()) {
        if let pending, now.timeIntervalSince(pending.createdAt) < lifetime { return }
        pending = Request(id: UUID(), createdAt: now)
    }

    mutating func resolve(now: Date = Date(), active: Bool, ready: Bool,
                          anotherSheet: Bool, recorderPresented: Bool) -> Delivery {
        guard let pending else { return .waiting }
        guard now.timeIntervalSince(pending.createdAt) < lifetime else {
            self.pending = nil
            return .expired
        }
        guard active, ready else { return .waiting }
        if recorderPresented {
            self.pending = nil
            return .keepRecorder
        }
        guard !anotherSheet else { return .waiting }
        self.pending = nil
        return .showRecorder
    }
}

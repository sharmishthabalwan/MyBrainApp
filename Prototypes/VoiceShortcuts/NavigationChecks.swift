import Foundation

@main struct NavigationChecks {
    static func main() {
        let now = Date(timeIntervalSince1970: 1000)
        var n = VoiceCaptureNavigation()
        n.request(now: now); let id = n.pending!.id
        for _ in 0..<10 { n.request(now: now.addingTimeInterval(1)) }
        precondition(n.pending?.id == id)
        precondition(n.resolve(now: now, active: false, ready: true, anotherSheet: false, recorderPresented: false) == .waiting)
        precondition(n.resolve(now: now, active: true, ready: false, anotherSheet: false, recorderPresented: false) == .waiting)
        precondition(n.resolve(now: now, active: true, ready: true, anotherSheet: true, recorderPresented: false) == .waiting)
        precondition(n.pending?.id == id)
        precondition(n.resolve(now: now, active: true, ready: true, anotherSheet: false, recorderPresented: false) == .showRecorder)
        precondition(n.pending == nil)
        precondition(n.resolve(now: now, active: true, ready: true, anotherSheet: false, recorderPresented: false) == .waiting)
        n.request(now: now)
        precondition(n.resolve(now: now, active: true, ready: true, anotherSheet: false, recorderPresented: true) == .keepRecorder)
        precondition(n.pending == nil)
        n.request(now: now)
        precondition(n.resolve(now: now.addingTimeInterval(31), active: true, ready: true, anotherSheet: false, recorderPresented: false) == .expired)
        precondition(n.pending == nil)
        n.request(now: now); let old = n.pending!.id; n.request(now: now.addingTimeInterval(31))
        precondition(n.pending!.id != old)
        print("PASS: 13 navigation assertions; duplicate requests, loading/background/modal gates, existing session, consume-once, expiry and renewed request.")
    }
}

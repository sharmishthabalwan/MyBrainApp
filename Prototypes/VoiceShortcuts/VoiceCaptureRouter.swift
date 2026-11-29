import Combine
import Foundation

@MainActor final class VoiceCaptureRouter: ObservableObject {
    static let shared = VoiceCaptureRouter()
    @Published private(set) var requestID: UUID?
    @Published private(set) var startupFinished = false
    func finishStartup() { startupFinished = true }
    private var navigation = VoiceCaptureNavigation()

    func requestOpen() {
        navigation.request()
        if requestID != navigation.pending?.id { requestID = navigation.pending?.id }
    }

    func resolve(active: Bool, ready: Bool, anotherSheet: Bool,
                 recorderPresented: Bool) -> VoiceCaptureNavigation.Delivery {
        let result = navigation.resolve(active: active, ready: ready,
                                        anotherSheet: anotherSheet, recorderPresented: recorderPresented)
        if requestID != navigation.pending?.id { requestID = navigation.pending?.id }
        return result
    }
}

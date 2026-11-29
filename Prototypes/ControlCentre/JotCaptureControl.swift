import AppIntents
import SwiftUI
import WidgetKit

@main struct JotCaptureControlBundle: WidgetBundle {
    var body: some Widget { JotCaptureControl() }
}

struct JotCaptureControl: ControlWidget {
    static let kind = "local.mybrainapp.controlharness.openVoiceCapture"
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenJotVoiceCapture()) {
                Label("Open voice capture", systemImage: "mic")
            }
        }
        .displayName("Open Jot recorder")
        .description("Open the recorder, then tap Record. Microphone does not start automatically.")
    }
}

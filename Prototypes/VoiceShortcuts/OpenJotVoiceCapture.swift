import AppIntents

/// Opens the existing recorder. The foreground UI owns permission and audio.
struct OpenJotVoiceCapture: OpenIntent {
    static var title: LocalizedStringResource = "Open voice capture"
    static var description = IntentDescription("Open Jot's recorder. Tap Record to begin; this shortcut does not start the microphone.")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication
    @Parameter(title: "Destination") var target: VoiceCaptureDestination

    init() { target = .voiceCapture }

    @MainActor func perform() async throws -> some IntentResult {
        VoiceCaptureRouter.shared.requestOpen()
        return .result()
    }
}

enum VoiceCaptureDestination: String, AppEnum {
    case voiceCapture
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Capture destination"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [.voiceCapture: "Voice capture"]
}

struct JotVoiceShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenJotVoiceCapture(),
                    phrases: ["Open voice capture in \(.applicationName)"],
                    shortTitle: "Open voice capture", systemImageName: "mic")
    }
}

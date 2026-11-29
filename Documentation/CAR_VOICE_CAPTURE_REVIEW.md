# Offline Jot in the car · review

**Current UI checkpoint:** [Open the single CarPlay/widget visual review and run guide](CARPLAY_UI_REVIEW.md). The 23 November foundation evidence below is historical; native screens and a real WidgetKit extension now exist.

23 November 2026 · Separate branch `codex/car-capture-feasibility`. A small prototype is implemented; **it is not a working CarPlay or Android Auto app yet**.

**Scope:** tap Jot → a local greeting asks what to note → speak freely → Stop saves the original voice audio locally. Pause/Resume acts immediately. Discard asks for confirmation; silence/cancel keeps the audio. No note browsing, typing, organising, cloud transcription or online AI dependency.

This can be a scripted offline conversation; it does not need an offline LLM. Recognising spoken commands locally still needs a validated, available engine. None is installed or connected by this prototype.

| Surface | Current finding |
| --- | --- |
| **CarPlay app** | Apple allows microphone input for navigation/voice-conversation apps with the voice-control template. Whether this specific Jot experience qualifies remains an Apple eligibility gate. [Developer Guide, pp. 8, 14, 30](https://developer.apple.com/download/files/CarPlay-Developer-Guide.pdf). |
| **CarPlay widget** | Widget buttons can work on touchscreens, but that alone does not grant recording access. [Widget behaviour](https://developer.apple.com/documentation/widgetkit/adding-standby-and-carplay-support-to-your-widget). |
| **Android Auto / Automotive** | Car microphone APIs exist, but a generic notes recorder is not a listed car-app category. Car widgets are being introduced; a supported recording route still needs validation. [Categories](https://developer.android.com/training/cars), [microphone API](https://developer.android.com/training/cars/apps/library/car-microphone). |

**Implemented:** a capability-gated coordinator for greeting, start, Pause/Resume, Stop/save, confirmed Discard and safe retry. **25 synthetic checks and an iOS 18 source type-check pass.** No actual microphone, speech recognition or car was tested. No app screens changed, so there are no real Simulator screenshots to show.

**Next:** review the voice-conversation eligibility pitch and approve an isolated native template/command-engine experiment only once its gate is satisfied. No entitlement request, account change, SDK/model installation or full Android app was performed.

[Evidence, staged plan and test matrix](CAR_VOICE_CAPTURE_PLAN.md).

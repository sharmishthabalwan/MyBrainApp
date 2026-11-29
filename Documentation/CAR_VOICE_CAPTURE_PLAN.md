# Car voice capture · scope, implementation and gates

23 November 2026. User authorised a separate parallel branch for CarPlay and its Android equivalent, then explicitly requested planning and the smallest justified implementation. Follow-up steering specifies an offline Jot conversation and optional Pause/Stop/Discard controls. This branch contains an isolated coordinator prototype and tests, not platform approval or a complete app.

## Exact product contract

1. Driver taps Jot in an eligible car surface. Use a bundled/local greeting, for example: “Hi, I’m Jot. What would you like to note?” Begin user-note capture only after greeting playback completes so prompt audio is excluded.
2. Continue preserving original voice audio across replies. Transcription is optional and cannot block saving. Do not require a cloud account, network speech service or online LLM.
3. Pause immediately pauses note content. Resume continues the same capture ID. Hands-free Resume requires a local command listener that may continue using the microphone while note content is paused; do not describe this as microphone-off privacy. No real listener is implemented here.
4. Stop requires no confirmation: stop microphone capture, finalize original audio and commit one local note before announcing saved. Finalization can take time; “immediate” means the command is accepted without a decision prompt, not zero IO latency.
5. Discard pauses note content, plays a local confirmation prompt, then deletes only the explicitly confirmed current unpublished draft. Cancel/silence retains it, resuming its previous note-capture state. Saved notes cannot be discarded through this car flow. Never treat a recognition timeout, weak hypothesis or arbitrary word in note content as confirmation.
6. Optional screen controls mirror the same actions. No typing, note lists, tagging, Areas, pinning, browsing or AI settings. No conflict-resolution UI. Future notes retain stable capture IDs and conform to the main latest-edit/recovery contracts; car capture does not choose a new sync engine.

A finite local command grammar is a feasible engineering direction, not a deployed recognizer. Command-vs-note separation (for example a dedicated “Jot” command phrase), confidence, endpointing, confirmation timeout and language support require a reviewed engine experiment. A generic offline LLM is unnecessary for the greeting/action flow. Installed-assets-only constraints remain: no download or server fallback. First microphone/voice setup should occur on the phone while parked, before relying on the car.

## Platform evidence and go/no-go

| Surface | Supported evidence | Gate / interpretation |
| --- | --- | --- |
| CarPlay voice-based conversation app | Apple’s current guide describes a voice-first launch responding to requests/actions; recording exception is tied to the voice-control template. Entitlement `com.apple.developer.carplay-voice-based-conversation` starts at iOS 26.4. [Guide, pp. 8, 14, 30](https://developer.apple.com/download/files/CarPlay-Developer-Guide.pdf). | Our inference: an offline, request-driven Jot conversation is worth a precise eligibility pitch. It is not automatically eligible merely by rebranding a recorder, and Apple approval remains unconfirmed. Do not impersonate navigation to gain its recording exception. |
| CarPlay widget / Live Activity | Small widgets appear in CarPlay; touchscreen buttons/toggles can act, while app-opening has its own CarPlay-integration requirement. Non-touch controls are inactive. [WidgetKit guidance](https://developer.apple.com/documentation/widgetkit/adding-standby-and-carplay-support-to-your-widget). | Appearance/interactivity does not establish recording permission. Do not ship a generic Record widget as a loophole around recording restrictions. A phone widget and CarPlay template are different surfaces. |
| iPhone recording intent | `AudioRecordingIntent` is available from iOS 18; Apple requires an active Live Activity while recording on iOS. [Protocol](https://developer.apple.com/documentation/appintents/audiorecordingintent). | Useful alongside the separate phone-shortcut track. It is not proof of CarPlay eligibility or a substitute accepted by the owner. |
| Android Auto | Projects a phone app through host-supported services. [Overview and category list](https://developer.android.com/training/cars). | Supported categories include audio media, communication, navigation, POI, IoT and weather; parked categories add video/games/browser subject to platform/track restrictions. Generic voice notes are not listed. API access does not establish eligibility. |
| Android Automotive OS | App is installed on the vehicle, separately from Android Auto projection. [Same overview](https://developer.android.com/training/cars). | A standalone car app needs its own local storage, lifecycle and transfer design. It is not obtained by adding a phone widget. No full Android client is authorised here. |
| Android car microphone | `CarAudioRecord` is in Car App Library 1.3.0, requires Car API 5, and exposes 16 kHz raw audio. [Reference](https://developer.android.com/reference/androidx/car/app/media/CarAudioRecord). Permission and audio-focus handling are required; loss of focus stops capture. [Guide](https://developer.android.com/training/cars/apps/library/car-microphone). | Technically useful to eligible car apps. No Android note-capture eligibility or actual microphone route has been demonstrated. |
| Android car widgets | Google’s current design guidance describes widgets coming first to Android Auto, then Google built-in, using glanceable adaptive layouts. [Adapt Widgets for Cars](https://developer.android.com/design/ui/cars/guides/flows/widgets?authuser=3). | Rollout/host availability and recording-capable action contracts remain unverified. The guide was available in the search index, while direct fetch returned 404 during this check. Do not claim either universal availability or that Android has no car-widget programme. |

Android phone background recording has additional service/permission rules: Android 14+ microphone foreground services declare the microphone type/permission and need granted `RECORD_AUDIO`; background starts are restricted. [Service types](https://developer.android.com/develop/background-work/services/fgs/service-types#microphone), [background restrictions](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start). A widget interaction does not by itself prove that every while-in-use restriction is satisfied. No foreground-service workaround is proposed.

Apple’s guide was checked through its official indexed page excerpts; direct PDF fetch exceeded the web tool size limit. This is documentation research, not entitlement approval. Current official pages were checked on 23 November 2026.

## Implemented bounded prototype

`Prototypes/CarVoiceCapture/CarVoiceCaptureCoordinator.swift` defines an actor-isolated, voice-only session coordinator and a `CarVoiceBackend` adapter contract. It gates all starts on approved recording use case/category, active permitted surface, microphone permission, audio focus, route, local command readiness and local prompt readiness. A denied gate performs no backend start or audio-file creation. Revocation/disconnection stops a pending/active owned capture and follows local save/recovery rules.

The state machine supports scripted greeting-before-capture, coalesced repeated starts/stops, delayed-start stop requests, Pause/Resume, Stop/save, confirmed-only draft Discard, safe cancellation and idempotent save retry by capture ID. An identity-mismatched save receipt is not success. A stop/finalization error is not announced as saved; retryable save failure keeps the draft. No speech engine, audio session or cloud code is hidden behind these states.

The adapter must reuse the main recording/audio-vault/repository pipeline rather than create a second audio store. Read current `RecordingController`, `AudioSessionControl` and Stage 6A review from the original checkout readonly. No production code was copied: this prototype adds the car interaction boundary only. Current phone recording is foreground-gated; connecting a car scene requires a separately reviewed lifecycle adapter, not simply calling `RecordingController.start` from a widget. The backend must release owned recording resources even when finalization reports an error and refuse Discard after note commit.

This worktree starts at committed `HEAD`, so it does not contain the original checkout’s many unfinished changes. Do not merge its older app/project files over those changes. Integrate only reviewed prototype paths later. No Core Data migration, app target, entitlement, permission declaration or platform UI was changed.

## Actual checks and limits

Run from this branch:

```sh
python3 Prototypes/CarVoiceCapture/run_checks.py
```

**25 checks pass**, Swift 6 warnings-as-errors build, plus iOS 18 Simulator-target source type-check. Log: `/private/tmp/JotCarVoiceFinalChecks.log`. Executable checks ran on macOS using a synthetic backend. AVFoundation generated a tiny local WAV; native decode verified its sample rate/frames and exact copied bytes survived the simulated save/retry. No actual microphone was used.

Coverage: all seven capability gates; start/Stop/save; duplicate and concurrent invocation; save failure before/after backend commit; interruptions/revocation; stop during delayed start/greeting; no duplicated saving; start/stop errors; wrong save identity; next capture; Pause/Resume; confirmation-required Discard; cancellation/silence semantics; Stop during confirmation; saved-note protection. The test backend models one local note receipt per capture ID, not the real database. Coordinator state is in memory: durable capture/restart recovery must come from the production backend and is not proved by these tests.

No `kotlinc`, `adb`, `sdkmanager` or `gradle` was found in PATH, nor an SDK at the default `~/Library/Android/sdk` location. No Android build ran; this does not prove no SDK exists anywhere on the Mac. No tool, model or dependency was installed.

## Small next checkpoints, pending review

| Increment | Dependencies | Acceptance tests |
| --- | --- | --- |
| 1. This isolated coordinator | Native Swift; synthetic backend only. | Passing checks above. Review source boundaries and eligibility pitch. |
| 2. CarPlay eligibility + narrow native experiment | Explicitly approved account/entitlement step if required; valid category and real target OS. A simulator can test allowed templates without proving production approval. | Voice-first launch; ready/recording/paused/saving/saved/error states; no browsing/text entry; touch and non-touch car behaviour; no microphone start if eligibility fails. |
| 3. Local command and microphone adapter | Separately reviewed speech/microphone permissions, installed assets, audio-session/lifecycle changes; reuse durable original storage. | Greeting excluded from original audio; a phrase is captured offline; Pause/Resume/Stop commands distinguished from note text; silence/cancel never Discards; denial/interruption/focus loss/disconnect; original retained on recognition/save failure. |
| 4. Actual car/device acceptance | Real iPhone/OS/vehicle; car permission/route established while parked first. | Airplane mode, locked phone, cold app start, route changes, competing media/call, duplicate commands, restart and exactly-once note import. Native CarPlay approval and runtime tests are separate evidence. |
| 5. Android equivalent gate/prototype | Confirm category or widget action policy and supported host; approve Android SDK/toolchain/install scope separately. | Android Auto projection versus Automotive local install; API/host version guard; mic runtime grant/focus; offline original durability/restart; no false successful note on process loss. |

Siri/App Intents or Android phone widgets can be optional adjacent routes; they are not silently substituted for the requested car experience. No paid-service/account/portal changes, SDK/model installation, commit or push occurred. Stop for owner review before a live platform integration.

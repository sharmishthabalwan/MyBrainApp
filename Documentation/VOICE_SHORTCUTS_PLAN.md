# CAP-10 · native iPhone voice-shortcut plan

23 November 2026 · Proposal only. Read the [short owner review](VOICE_SHORTCUTS_REVIEW.md) first.

**Phone UI policy update:** the later [recording interaction revision](#phone-recording-interaction-revision) proposes the three visible controls Discard · Pause/Resume · Save. Save ends capture and commits audio; no fourth permanent Stop button is inferred. Earlier baseline descriptions remain facts about current code, while exact interruption behaviour is not changed by this planning update. No implementation is authorised by this planning update.

## Baseline and isolation

This worktree is `/Users/mauve/.codex/worktrees/voice-shortcuts-plan/MyBrainApp`, branch `codex/voice-shortcuts-plan`, starting at merged commit `d7a62bd`. Current uncommitted app work was deliberately not copied or modified. Requirements and recording source were inspected read-only in the active checkout `/Users/mauve/Library/Mobile Documents/iCloud~md~obsidian/Documents/MyBrainApp`: AGENTS, README, ROADMAP, PRD §4.1.2/4.7/4.8, Stage 6A and 6B reviews, RecordingController/RecordingView and launch/store boundaries. This planning branch's older app source is not an implementation baseline to merge over the active work.

CAP-10 is P1/M2 after durable voice capture. Existing capture is foreground-only; the controller checks app activation and microphone permission, and the view stops on leaving the active scene, interruption or input-route loss. The later Stage 6A note and current code supersede the old manual-save walkthrough: normal Stop finalises and saves automatically, retaining failed saves for retry. Audio/transcript acceptance on a physical phone remains open. No change to these guarantees is implied here.

## Recommended implementation shape

1. **Navigation first:** publish an App Shortcut using an `OpenIntent` with one stable “voice capture” destination. It opens the existing recorder in its ready state; the user taps Record. Both system entry points route into this same destination. This avoids introducing a second recorder, database writer or hidden microphone operation in an intent handler. It is explicitly not the final one-press recording outcome.
2. **A Control Centre button:** add one Widget Extension control using `ControlWidget`, `StaticControlConfiguration` and `ControlWidgetButton`, backed by that same `OpenIntent`. Share only its intent/destination declarations with the app and extension as Apple requires. Recording/storage code runs in the main app; the widget extension must not instantiate the library or activate the microphone. A stateless button needs no shared recording-state database or new App Group.
3. **Direct recording later:** after review, adopt `AudioRecordingIntent` for explicit Start and Stop-and-save actions, with ActivityKit lifecycle/UI. Do not present a plain navigation intent as background audio capture or sidestep the protocol's Live Activity requirement. Prove system activation, cancellation and Live Activity failure before permitting automatic microphone start. This is a separate capability/lifecycle increment.

App-level routing should coalesce simultaneous launches. When already recording, navigate to the existing session instead of starting or stopping it implicitly. During permission/preparation/finalisation/save, preserve the single session and show actual progress. Intent completion means “recorder opened” for the first increment, not “recording started” or “saved”. Never report a successful save before the existing audio-vault/file plus database commit completes.

Require local-device authentication for the first foreground routes. The system's default intent policy allows locked execution; that is not proof that microphone, protected files or UI are available. A cancelled unlock leaves no session. Once foregrounded, microphone permission remains a user-visible in-app request, with denial and unavailable-input handling. Use a bounded navigation/preparation request with cancellation; do not leave a stale request that starts recording later. On recovery/startup, surface existing unfinished audio rather than silently making a second session.

Stop uses the existing finalise/validate/publish/commit pipeline and stable session/note/asset IDs. Retry cannot duplicate a note. Save failure retains audio and clear retry/recovery status. Transcription remains separately invoked and independent of capture; no model download or server fallback is added. The latest-edit-wins vault policy does not alter original audio retention or create a shortcut-specific sync writer.

## API evidence and OS boundaries

Official Apple references were checked on 23 November 2026. These establish API contracts, not tested runtime success.

| API or route | Verified contract and proposed use |
| --- | --- |
| [OpenIntent](https://developer.apple.com/documentation/appintents/openintent) | iOS 16+. Brings the app foreground to display a destination. Reuse it for both opening routes. |
| [ControlWidget](https://developer.apple.com/documentation/swiftui/controlwidget) and [StaticControlConfiguration](https://developer.apple.com/documentation/widgetkit/staticcontrolconfiguration) | iOS 18+. Matches the current iOS 18 minimum. Control UI belongs in a Widget Extension. |
| [Controls creation and app opening](https://developer.apple.com/documentation/widgetkit/creating-controls-to-perform-actions-across-the-system) | Apple supports OpenIntent actions for control buttons and requires intent target membership in app and widget extension for app opening. A button may open a particular screen. |
| [Action Button shortcut setup](https://support.apple.com/guide/shortcuts/run-shortcuts-with-the-action-button-apdfea15680b/ios) | The owner chooses the shortcut in Settings; app code cannot assume or silently change this hardware assignment. |
| [AudioRecordingIntent](https://developer.apple.com/documentation/appintents/audiorecordingintent) | iOS 18+. Current docs require a Live Activity for the duration of audio recording on iOS; recording stops without it. This is not yet in the app. |
| [Live Activities](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities) | Adds ActivityKit lifecycle and Widget Extension presentations. Disabled/unavailable Activity support must produce an honest foreground fallback, not a false recording state. |
| [supportedModes](https://developer.apple.com/documentation/appintents/appintent/supportedmodes) | iOS 26+. Do not unconditionally use it in an iOS 18 target; OpenIntent already provides foreground opening. Later specialised intents need version-safe runtime configuration. |
| [openAppWhenRun](https://developer.apple.com/documentation/appintents/appintent/openappwhenrun) | Deprecated in iOS 26 in favour of supportedModes. Apple's docs warn that true errors when executing in an app extension; do not use it as the control-extension app-launch fix. |
| [Local-device authentication](https://developer.apple.com/documentation/appintents/intentauthenticationpolicy/requireslocaldeviceauthentication) | iOS 16+. Requests unlock on the device running the intent. Authentication does not itself confer microphone/background privileges. |

The installed iPhoneSimulator27.2 SDK declarations were inspected read-only for AppIntents: AudioRecordingIntent iOS 18 availability, supportedModes iOS 26 and the openAppWhenRun deprecation agree with the current documentation. No application code was compiled or run for this plan. The owner previously reported iOS 26.7.1 on an iPhone 15 Pro Max; confirm the actual version on hardware before acceptance. An OS report or device name does not prove a supported lock-state flow.

## Separate review checkpoints

| Increment | Deliverable, dependencies and acceptance |
| --- | --- |
| **S1: foreground App Shortcut** | Reviewed local changes to main-app destination routing and intent declarations. No schema, background mode or Live Activity. Coalescing/timeout/cancel tests; foreground/cold-start route to ready recorder; existing capture regression with generated audio. Screenshots clearly labelled when fixtures are used. Does not complete direct-start CAP-10. |
| **S2: native Control Centre button** | Reviewed new Widget Extension/project/signing configuration without Apple-account changes. Same destination and authentication policy. Build both targets at iOS 18 and current SDK; test gallery presence, open route, repeated presses and large text/VoiceOver. No recording toggle or shared-state promises. |
| **S3: direct start/stop design then implementation** | Owner reviews Live Activity support, any background-audio mode/lifecycle change, Stop/save behaviour, permission failures and protected-file access first. One authoritative session coordinator, current recording screen retained, no extra audio writer. Start indicator only after real recorder success; Live Activity rejection stops/avoids automatic capture and offers manual foreground route. Background/locked continuation stays unpromised until physical tests pass. |
| **S4: real-device CAP-10 acceptance** | Configure both entry points on the intended iPhone. Test actual microphone/audio, app states, lock/unlock, airplane mode, save/relaunch/restart and exactly-one note. Record OS/build versions and observed restrictions. Simulator fixtures cannot satisfy this gate. |

Do not implement S2 while another chat owns the same project/screens. Integrate the accepted current baseline first, coordinate ownership and review each increment. No commits, merges or publishing are implied by this planning branch.

## Required acceptance matrix

Run every row for both Action Button and Control Centre on the physical iPhone; use disposable spoken phrases. These are planned tests, not passing results.

| Scenario | Expected result / evidence |
| --- | --- |
| Foreground, permission granted | S1/S2 opens one ready recorder; manual Record captures real speech. S3 must prove automatic Start separately. |
| App backgrounded / not running / user force-quit | Record each separately. Supported foreground transition or honest unlock/open fallback; no success claim before capture. One session after rapid repeat. |
| Locked, unlocked after request, unlock cancelled | First route requires device authentication. Cancellation creates no recording. Never promise capture while still locked. |
| First microphone request / denied / restricted | Accurate prompt or error, no recording indicator without microphone start; no phantom note. Retrying does not start a late abandoned request. |
| Airplane mode, installed transcription unavailable | Real original audio plays after stop and relaunch. No transcription/network dependency; title/body may remain empty for audio. |
| Invoke again while recording, preparing or saving | Same session stays visible. No duplicate start, implicit stop, discarded draft or duplicate note. |
| Stop, repeated Stop, save failure and retry | Stable IDs and one final note; audio retained until successful commit. “Saved” only after durable persistence. |
| Incoming call / route removal / scene inactive / phone locks | Retain existing foreground stop/finalise behaviour in S1/S2. S3's approved alternative requires its own evidence. No silent continuing claim. |
| Termination during finalise or save / relaunch / phone restart | Existing recovery retains available original; no duplicates. Unfinalised/unplayable audio is reported honestly. |
| Live Activities disabled, denied, ended or failed | S3 does not claim recording; preserves available audio and offers foreground fallback. No indefinite microphone session after indicator ends. |
| Screen reader, largest text and control gallery | Descriptive microphone label, meaningful focus order, hittable Stop/retry, legible states; do not expose private note text in system controls. |
| Unsupported older API/runtime or invalid route | Normal in-app capture remains usable. Availability guard avoids extension load failure; show honest setup guidance. |

Preserve original file bytes/checksums through the existing backup/clean-restore checks once this integration is built. No shortcut-specific storage migration is proposed. Original retention and recoverable deletion policies remain unchanged; new deletion, cloud, model or paid-service changes need separate review.

## Deliberate exclusions and verification

Watch gestures, native Watch recording, Siri hands-free completion, CarPlay eligibility/entitlements and a Mac recorder are separate product gates. A Live Activity appearing on another system surface is not a native CarPlay app or entitlement approval. There is no background or locked-device capture guarantee from this design.

Created only this document and the short review in the isolated worktree. Verified official references/API availability, local branch/isolation, document links and diff whitespace. No executable tests, Simulator screenshots, microphone capture, device/account/permission/settings changes, dependency installation, source/project edits, commit or push. Current app results referenced above are prior reviews, not rerun here. Stop for owner review of S1 before implementation.


## Phone recording interaction revision

**Required addendum pending:** the owner will type the additional intended narration. This is the confirmed text/visual portion only; scope is not final and no recording implementation should begin until that addendum is incorporated.

23 November owner direction: a WhatsApp-style phone recorder, with tapping Record, duration, optional hold/swipe-up-to-lock, Pause/Resume, confirmed Discard after pause, and a Save icon replacing Send to end and save recording. See the [short recording review](PHONE_RECORDING_UX_REVIEW.md). The parent agent inspected 12 frames from the 47.94-second supplied screen recording. Observed: an initial regular microphone; held recording with timer, slide-to-cancel and up-lock; locked recording with timer/waveform and trash/Pause/Send; then a paused playback/scrubbable waveform with Resume. No sampled frame establishes a discard confirmation. The owner explicitly requires confirmation and Save, so those override reference conventions. Source video and private extracted frames remain outside Git. Reference inspection found no audible narration: the parent agent reports all 4,185,984 extracted stereo PCM samples were zero (47.460 seconds of extracted audio; 47.943-second video). The separately approved on-device recogniser returned “No speech detected”. Private evidence is retained at `/private/tmp/JotVoiceReferenceReview.log` and `/private/tmp/JotNarrationRecognition.status`; no video, frames or extracted audio were copied into this branch. Requirements therefore come only from the owner’s text and observed visuals, not an invented transcript. The parent has asked for any additional intended spoken requirements in text.

### Separate recording, finalisation and saving

Current `RecordingController.stop()` calls finalise and then save. `RecordingView` also invokes stop for inactive scenes, interruption, route loss and disappearance; delegate completion/error and the ten-minute limit feed into that path. The visible Save action can reuse that finalise-and-save pipeline; gesture pause/release must not accidentally call it. The proposed phone state machine separates ready/preparing, recording, paused, finalising, optional review/recovery, saving, saved and recoverable error. The three main controls are Discard · Pause/Resume · Save, not an extra permanent Stop CTA. A separate “end without saving” action is not required by the available typed/visual reference; do not invent one. The clip supplies no audible narration. Lock/hold is an interaction mode, not a second audio session or a persistence state.

- Tap Record enters microphone preparation once, then recording only after actual success. Permission delay/rejection cannot leave a gesture that starts later after release/cancel. Rapid taps and shortcut launches coalesce into one draft/session.
- Tap Record starts in hands-free/locked mode. Optional press-and-hold records while held, and an upward swipe or tap Lock latches it. Releasing an unlocked hold pauses the draft rather than sending, saving or discarding. A slide-to-cancel is only a request to pause and show confirmed Discard. Accessible tap Record, Lock, Pause, Resume, Save and Discard actions are explicit. Gesture thresholds/haptic feedback remain implementation details to test, not additional saving or deletion rules.
- Pause stops capturing samples without publishing a saved note. It exposes playback/scrubbing and Resume for the same draft; stop preview playback before resuming capture. Resume checks app activation, route and native success; it must not overwrite the first section or append paused wall time. Save itself ends capture; no separate visible Stop control is assumed. Save is available while recording, paused or in a recovered review: it ends capture/finalises if necessary, then uses existing byte validation/publication and one note/asset transaction. Double Save stays idempotent. Only successful durable commit produces Saved.
- Show elapsed recorded-audio duration; do not use wall time including pauses. Cache native duration before stop, because native `currentTime` becomes zero after stop; confirm final duration using inspected audio metadata. Keep the existing ten-minute audio limit and byte bound unless a later scope review changes them. Repeated Resume must not reset or multiply the limit.
- Discard first pauses/finalises as needed, then asks to remove only the current unsaved draft. Cancelling that confirmation preserves it; no automatic Resume while a destructive confirmation is open. Saved originals and their retention policy are unaffected. The reference does not establish a new background/interruption auto-save policy. Preserve current available-audio recovery and make no automatic deletion; a later approved implementation must explicitly document whether each system stop finalises/saves or returns to review. Do not silently change every lifecycle call site under a visual-control change. Protect against late callbacks from an older session.

### Pause/resume durability decision gate

Apple supports [pause()](https://developer.apple.com/documentation/avfaudio/avaudiorecorder/pause()) and [record()](https://developer.apple.com/documentation/avfaudio/avaudiorecorder/record()) to pause/resume the same live recorder. [stop()](https://developer.apple.com/documentation/avfaudio/avaudiorecorder/stop()) closes the audio file, and [currentTime](https://developer.apple.com/documentation/avfaudio/avaudiorecorder/currenttime) becomes zero after stop. These are verified API contracts, not runtime audio-continuity evidence.

Proposed first implementation uses same-recorder Pause/Resume during one foreground session, with the existing stable draft/note/asset identity. Paused data must not be finalised into an immutable `AudioAsset` and then resumed in place: `AudioVault.finish` stores/checks asset metadata and later changes are rejected as changed-file. A native stop/finalisation is final for that encoder; Resume-after-native-Stop is not inferred. Save ends/commits capture. A separate manual end-to-review control is not specified by the available reference or typed request. A process restart offers recovery/review of available material, not an unproven continuation of the old encoder.

Paused playback is a requirement from the reference. Prove a playable preview/scrubbing path without mutating the original capture or freezing its asset metadata before Resume. A read-only preview checkpoint/copy may be needed; it must be labelled temporary and never become a saved note. If native same-file paused preview cannot be validated, review a segmented/checkpoint design before implementing the full interaction rather than silently removing paused playback.

A paused AAC file may still be unfinalised. Do not promise crash-safe or cross-restart Resume from an in-memory paused state. Prove whether same-file pause creates a playable durable checkpoint with actual native audio. If that is insufficient, stop and review a segmented-draft/journal format before changing storage: each segment needs stable order, format/duration/checksum, safe combination without gaps/duplication, rollback and original retention. No segmented format, migration, transcoding or draft-journal-version change is authorised by this document.

### Shortcut and platform boundaries

Navigation-only S1/S2 still opens the ready recorder and the user taps Record. It must not secretly auto-start merely to match the new in-app tap interaction. If the owner wants Action Button/Control Centre invocation itself to begin capture, that remains S3 with `AudioRecordingIntent`, mandatory Live Activity, explicit microphone/foreground/authentication behaviour and device evidence. An invocation during recording/paused/review returns the same session and preserves its state; it never toggles Pause or Save implicitly.

The phone explicit-Save policy is not automatically a hands-free/car interaction. CarPlay, Siri/voice completion and Watch remain separately constrained; do not copy phone hold/swipe/pause controls onto a driving surface or quietly change a future hands-free Stop-and-save contract. New background recording or locked continuation still requires its own reviewed lifecycle/permission evidence.

### Focused acceptance additions

These are planned, not passing tests. Before recording implementation, review this release/lock/Save behaviour and the paused-recovery limitation. Exact hit areas/animation and native paused-preview feasibility remain engineering acceptance gates.

1. Tap start (hands-free) and optional hold start create one session; drag-to-lock and tap Lock agree. Release of an unlocked hold pauses, never saves/discards; slide-to-cancel requests confirmation. Tap and VoiceOver alternatives cover every action; cancelled permission/gesture cannot start late.
2. Record phrase A, pause with an audible clock/source running, play/scrub A without changing capture bytes, resume phrase B, then Save. Playback contains A and B in order, no duplicated first segment, and no paused interval; file duration and UI timer agree within a tested tolerance. Repeat pause/resume and reach the total audio limit.
3. Save while recording, paused and reviewing each finalises/commits once; it never sends externally. Pause → Discard → Cancel retains the paused draft; confirmed Discard removes only its own unsaved files. Rapid Discard/Save cannot race or remove a committed original. Save failure keeps title/audio/IDs for retry and relaunch recovery.
4. Record/test the explicit approved limit/interruption/route-loss/scene-inactive/disappearance policy; this visual plan does not silently override current finalise/auto-save behaviour at all those call sites. Available audio remains saved or recoverable according to the chosen policy, or honestly reported unfinalised/unplayable with files retained. Do not claim cross-restart Resume.
5. Active, paused, reviewing and saving states reject duplicate starts from UI or either shortcut. Repeated Save and late delegate callbacks produce exactly one saved note and no stale session teardown.
6. Native microphone and real-device audio tests remain necessary; generated fixtures can test state/storage but cannot establish pause continuity, route behaviour or spoken content. Capture real Simulator screenshots of implemented states with synthetic content; reference video is inspiration, not product-test evidence.


### Recording-reference revision checks

The three planning documents were checked for valid local links/anchors, consistent three-control UI, explicit Save semantics, paused playback/durability limits and diff whitespace. The active app, schema, journals, entitlements, microphone permissions and current source checkout remain untouched by this agent. Parent-agent local reference analysis is evidence about the supplied clip only, not a new app recording test or validation of pause continuity. No executable code, Simulator screenshots, commit or push was produced for this revision. Screen samples are reference observations, not Jot product screenshots. The next step is incorporating the owner’s required typed addendum, then review of the complete recording interaction before implementation.

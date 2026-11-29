# Phone recording controls · isolated review

25 November 2026. Implemented as an overlay in `Prototypes/PhoneRecording` on `codex/voice-shortcuts-plan`; the source app checkout and project remain untouched. The owner’s [typed clarification](PHONE_RECORDING_UX_REVIEW.md) supersedes the old hold/slide/lock draft. Home microphone capture starts immediately; navigation-only shortcuts can open the ready screen with `autoStart: false`.

The recording view now includes a rolling waveform: the native recorder enables metering and samples average power every 250 ms, retaining at most 48 display levels. Pause freezes those levels. Test fixtures use a visibly labelled deterministic synthetic waveform; actual microphone metering remains untested. The APIs follow [Apple’s recorder metering documentation](https://developer.apple.com/documentation/avfaudio/avaudiorecorder/ismeteringenabled).

Tap Pause to freeze capture and duration; Resume continues the same draft and excludes paused time. Delete pauses first and asks; cancelling keeps that paused draft. The primary action becomes Save, which ends capture and commits a new note through the existing stable-ID journal/repository path. Failed saves retain the audio/title for retry. No fourth permanent Stop control was added.

Paused playback validates a disposable snapshot without finalising or mutating the original. If the native AAC snapshot is incomplete, the app explains playback is unavailable and keeps Resume/Save available. **Actual microphone paused playback/continuity remains unverified.** A synthetic native AAC encoder probe found an open writer’s copy unplayable, while the final file decoded to exactly four seconds. `AVAudioFile` is not `AVAudioRecorder.pause`; this is a reason for the guard, not proof that every paused recorder fails. A segmented/format redesign remains outside this checkpoint.

## Checks

- Debug app and test target: **build-for-testing passed** (arm64, ad hoc Simulator signing; iOS 18 deployment target).
- Synthetic native AAC probe: open snapshot rejected by decoder; finalised two-tone file decoded to 192,000 samples at 48 kHz (4.0 seconds). No microphone used.
- **4 distinct focused UI journeys passed across 5 executions** on iPhone 18 Pro Max / iOS 27.2: Pause timer freeze, fixture preview and Resume, explicit Save and one note after relaunch, saved audio title/body edit and relaunch; cancelled/confirmed Delete; failed Save retained audio/title and retried once; unavailable-preview fallback retained Resume/Save.
- The waveform addition rebuilt successfully and reran only the first journey: **1/1 passed**, including frozen duration/signal value, preview, Resume, explicit Save, one note after relaunch and saved title/body edits. The other three journeys were not repeated for this display-only change.
- **11/11 existing audio storage checks passed before the waveform addition**, including stable IDs/replay, failed database save/retry, original bytes after edit/reopen and missing/corrupt audio retention.
- Evidence: `/private/tmp/JotPhoneRecordingTests.xcresult`, `/private/tmp/JotPhoneRecordingTests.log`, `/private/tmp/JotPhoneRecordingBuildFinal.log`; waveform rerun `/private/tmp/JotPhoneRecordingWaveformTests.xcresult`, `/private/tmp/JotPhoneRecordingWaveformTests.log` and `/private/tmp/JotPhoneRecordingWaveformBuildFinal.log`. Synthetic fixtures do not validate microphone quality or actual native pause/preview/resume continuity. Release was not rerun for this overlay.

## Simulator screenshots

Raw `XCUIScreen.main.screenshot()` PNGs, exported without rotation, cropping or metadata changes. All audio shown is generated; the microphone is off. Recording, paused preview and saved-note images were refreshed after adding the waveform; Delete, retry and unavailable-preview images come from the initial passing run.

![Recording with duration and Delete / Pause / Save](Images/PhoneRecording/phone-01-recording.png)

Recording has a bounded, explicitly synthetic fixture waveform, elapsed duration and one visible action row.

![Paused fixture with preview and Resume](Images/PhoneRecording/phone-02-paused-preview.png)

The timer and waveform stay frozen; the generated preview started successfully before this capture.

![Confirmed deletion](Images/PhoneRecording/phone-04-confirm-delete.png)

Delete asks first; cancelling retains the same paused draft.

![Failed save retained for retry](Images/PhoneRecording/phone-05-save-retry.png)

Failed database save retains the audio and permits a successful retry.

![Unavailable snapshot fallback](Images/PhoneRecording/phone-06-unavailable-native-preview-path.png)

Injected unavailable-preview path explains the limitation and preserves Resume and Save.

![New saved audio note](Images/PhoneRecording/phone-03-saved-audio-note.png)

The new note retains its original audio. The test subsequently edits its title/body, goes Back, relaunches and verifies both edits and audio playback control remain.

## Recording safety policy

Existing automatic finalisation/save protection remains on app inactivity, audio interruption, input-route loss, the ten-minute limit and disappearance; paused drafts are covered too. These are exceptions to the explicit user Save gesture. Failed saves retain the existing recovery journal. No cross-restart Resume, locked/background capture, retention/deletion policy, permission or schema change is claimed.

## Saved notes and next requirements

Current `NoteDetailView` already edits saved audio title/body while retaining the audio. Existing storage tests cover edit/replay/reopen with byte preservation; current focused UI checks add title/body edit after audio save. Multiple audio clips per note and automatic asynchronous online AI transcription are retained requirements, with a [separate proposal](</Users/mauve/Library/Mobile Documents/iCloud~md~obsidian/Documents/MyBrainApp/Documentation/MULTI_AUDIO_AND_AUTOTRANSCRIPTION_PLAN.md>) in the source checkout. They need reviewed media relationships, export/restore/reconciliation compatibility, provider/consent/privacy/cost decisions, durable jobs and stale-revision protection. No schema migration, network call, account, model download or new permission is implemented here.

## Reproduce

```sh
python3 Prototypes/PhoneRecording/prepare.py --source '/Users/mauve/Library/Mobile Documents/iCloud~md~obsidian/Documents/MyBrainApp' --destination /private/tmp/JotPhoneRecordingHarness-new
xcodebuild -project /private/tmp/JotPhoneRecordingHarness-new/MyBrainApp.xcodeproj -scheme MyBrainApp -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath /private/tmp/JotPhoneRecordingDerived-new ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- build-for-testing
xcodebuild -project /private/tmp/JotPhoneRecordingHarness-new/MyBrainApp.xcodeproj -scheme MyBrainApp -destination 'platform=iOS Simulator,id=529DDE9E-41D3-4876-98A9-3397D106DF17' -derivedDataPath /private/tmp/JotPhoneRecordingDerived-new -parallel-testing-enabled NO -only-testing:MyBrainAppUITests/PhoneRecordingUITests -only-testing:MyBrainAppTests/AudioStorageTests CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- test-without-building
```

The destination must be new. `HARNESS_INPUTS.json` records SHA-256 of source files, overlays and prepared output. Source HEAD was `d7a62bd4d17cf4d18eacb2a64d031c7b3d6bebb5` plus the hash-recorded current uncommitted inputs; a post-copy comparison found zero changed source inputs. The harness uses `local.mybrainapp.recordingharness` and `group.local.mybrainapp.recordingharness`, separate from the live library. Current verification used `/private/tmp/JotPhoneRecordingHarness` and `/private/tmp/JotPhoneRecordingDerived`. No commit/push, dependency/account/signing-team change or live-app integration was made. Review this bounded UI before another recording/storage increment.

## Evening review

On an authorised real-phone run, record phrase A, Pause and wait, attempt preview, Resume with phrase B, then Save. Reopen and verify both phrases in order without paused silence; edit title/text, go Back and relaunch to confirm the audio remains. Try Delete → Keep recording, then confirmed Delete on disposable material. Actual microphone/permission prompts, phone routes/interruption/limits, native waveform levels, native paused snapshot availability, audible continuity, VoiceOver and full large-text/dark-mode acceptance remain pending. No phone install or signing change was attempted.

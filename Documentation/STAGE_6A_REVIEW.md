# Stage 6A — local recording, save and playback

Date: 3 November 2026. Approved by the owner's “start” after reviewing [the voice plan](STAGE_6_VOICE_PLAN.md). Earlier owner reviews remain pending. Stage 6B transcription is not authorized by this milestone.

## Implemented

Library has a microphone action, including while searching. The recording screen requests microphone access only after Record, shows elapsed time and Stop, then offers playback, optional title, Save and confirmed Discard. Saved recordings have playback in detail and survive app relaunch. Untitled audio rows use an audio label/duration without inventing a stored title or body. A supplied title is searchable; audio contents are not searchable yet. Text can be added later without removing the original audio.

Recording uses native AVFoundation, mono AAC/M4A at requested 48 kHz/64 kbps, with a ten-minute recording limit and a 25 MB asset safety limit. This initial flow is foreground-only: leaving the app, an audio interruption or losing the input route stops recording for review. There is no pause/resume, background/locked recording promise, transcription, speech permission, network service or model download.

The app retains saved originals without automatic deletion. Discard affects only a confirmed unsaved session after checking it was not committed. Save failure keeps audio and title available for retry. Unfinished recordings appear for review after relaunch; malformed, future-version, missing or damaged files produce recovery/error messages without resetting the library. An audio file killed before native finalization may be unplayable; it is retained and never labelled saved.

## Storage decisions

- Model V3 adds AudioAsset metadata and an optional inverse note relationship; V1/V2 are retained. Existing note IDs, text, capture snapshots, URLs, dates and revisions are preserved by migration.
- Private `Application Support/MyBrain/Audio`: versioned session journals/staging files and finalized originals under stable asset IDs/relative paths. Files use protection until first unlock after restart. The approved App Group and Share extension are unchanged and still accept text/URLs only.
- Finalize/decode/hash the file before publishing it. Atomically write/synchronize the complete original, then commit note + asset together in Core Data. Confirm Saved only after both succeed. Journals bridge interrupted file/database commits; replay never duplicates a recording or overwrites later edits. Cleanup removes recovery copies/journals, never committed originals.
- Playback verifies path, size, checksum and native decoder metadata. Missing audio does not hide other notes. Cancelled playback verification cannot start playing after its view closes.

## Verification

Latest passing results cover **34 unit/integration tests and nine distinct UI journeys with latest passing results across focused runs**, plus a Release Simulator build. These are isolated synthetic fixtures on iPhone 18 Pro / iOS 27.2, Xcode 27.2. This is not a claim that the entire 50-scenario suite was rerun or is green. The new largest-text contrast audit has an open finding, described below.

| Evidence | What it establishes |
| --- | --- |
| `/private/tmp/MyBrainApp-Stage6A-AudioSession-v7.xcresult` | All 34 unit/integration tests pass: 23 existing checks plus 11 audio checks. V1/V2 migration, exact audio-byte/hash preservation and playback decoding, failed DB save and retry, recovery before/after commit, replay/edit protection, duplicate asset identity, explicit unsaved Discard, damaged/missing files, unsafe paths/metadata, future journals/orphan reporting, cancelled/native playback and honest previews. |
| `/private/tmp/MyBrainApp-Stage6A-Final-v2.xcresult` | The active-search capture/retry regression passed. Current generated-audio save/play/relaunch, title/failure/relaunch recovery and simulated denial/Discard scenarios also pass in the v7 run. The largest-text audit initially passed in v2, but later repeats found the contrast issue below; it is not counted as a current passing UI scenario. |
| `/private/tmp/MyBrainApp-Stage6A-VoiceUI-v1.xcresult` | Existing editor typing/paste/edit/discard/retry/restart, inline links/body-first presentation, and actual combined text/URL Share Sheet import still pass. |
| `/private/tmp/MyBrainApp-Stage6A-ReleaseBuild-v8.log` | Release app and extension build. Main app declares the approved microphone purpose; no speech permission or extension microphone request. Fixture/denial test switches are absent from the Release executable. Build only; no Release runtime or signed-phone test. |

Save now dismisses title input and scrolls its error into view, with retained audio/title and retry. The normal-size recovery journey explicitly checks the keyboard is gone and the error is hittable, and passes (`Stage6A-Feedback-v5` and v7). Audio-session setup/teardown runs on a separate actor, with session ownership so a late Stop cannot deactivate a newer player. Playback verification cancelled by closing a view cannot start audio later.

**Open accessibility automation finding:** `/private/tmp/MyBrainApp-Stage6A-AuditDetail-v9.xcresult` reports contrast on “Play recording” at frame `(24, 858.33, 301, 162)` in a 402×874 screen, mostly outside the visible area. Its screenshots show black-on-white text or only a cropped control. This appears to involve offscreen auditing; it remains open, not suppressed or counted as a passing contrast audit. Dynamic Type, descriptions, touch targets, clipping and traits did not report failures in these runs. Secondary controls use primary high-contrast ink; the recording screen has an opaque navigation background and disables iOS 26+ scroll-edge fading with an availability guard. [Apple documents the scroll-edge effect control](https://developer.apple.com/documentation/swiftui/view/scrolledgeeffecthidden(_:for:)). Do not claim a full accessibility audit is complete.

UI recording fixtures have a pinned “Generated test audio. Microphone off.” notice. Hooks require Debug plus a valid isolated test-store UUID. Native AAC encoding/decoding and AVAudioPlayer start were exercised, but fixture capture is not a microphone test. Tests do not install models, grant microphone access, change host privacy settings or erase the normal library. Normal launch clears the Share Sheet test routing.

Screenshots attached to the result bundles above show generated-audio playback, save retry and largest-text review. Earlier exported captures are diagnostics and may predate the final layout. Fixture labels distinguish them from real voice capture.

## What remains unverified

**Actual microphone recording and the real iOS/Simulator-host permission prompts were not exercised.** Permission denial was injected, not changed through system Settings. Real-phone audio quality, airplane mode, interruptions/route changes, locked/background transitions, ten-minute recording behavior, true disk exhaustion, arbitrary process termination during encoding, and OS/device restart need hardware/runtime checks. No full dark-mode or spoken VoiceOver audit was run. Largest-text checks cover the tested review/error states, with the open contrast finding above; other recording states have not had a full audit.

The prior Safari automated keyboard-focus issue remains open; this milestone did not rerun or fix that scenario. Its earlier direct functional check is recorded in [Stage 5](STAGE_5_REVIEW.md). Backup/export/clean restore remain unavailable, so use disposable recordings. In-progress/unfinalized audio is not guaranteed recoverable after termination.

## Owner walkthrough, when ready

1. Run **MyBrainApp → iPhone 18 Pro** with **⌘R**, or use the updated Simulator app. Tap the microphone icon in Library, then **Record**.
2. Grant microphone access if you want to record. Simulator input also depends on its selected audio input and any Mac host microphone permission; handle those prompts explicitly. Speak a short disposable phrase.
3. Tap **Stop recording**, then **Play recording**. Confirm your actual words are audible; a generated fixture does not establish this.
4. Optionally enter a title and tap **Save recording**. Reopen the note from Library and play it. Stop/relaunch the app and verify it still plays.
5. Search a supplied title. On a separate new recording, try Discard/Keep recording, then confirmed Discard; it should not create a note. Denying microphone access should show an explanation without claiming recording began.

No need to run this now: the owner deferred manual testing. Stop for review before Stage 6B or another feature. No commit, push, Apple account, paid service, package/model installation or transcription-comparison work was performed.

## Bottom capture bar and automatic saving · 3 November 2026

The Library now has a centered bottom capture bar. Tap **Jot something down…** to type or the 56-point microphone orb to start a voice note. Tap **Stop recording** to save and return to Library. This supersedes the manual Save step in the earlier walkthrough. If the local save fails, the recorder retains the audio for retry or recovery after relaunch. Explicit discard still requires confirmation.

On a separate iPhone 18 Pro Max Simulator, capture during active search passed. Three focused recording UI checks passed with generated audio, covering automatic save and playback after relaunch, failed save and recovery into exactly one searchable note, and injected permission denial and explicit discard. Actual microphone input and device interruption behavior remain unverified.

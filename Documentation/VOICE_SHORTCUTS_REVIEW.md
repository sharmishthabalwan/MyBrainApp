# Action Button and Control Centre · review

**S2 now checked:** [Native Control Centre gallery and closed-app opening review](</Users/mauve/Library/Mobile Documents/iCloud~md~obsidian/Documents/MyBrainApp/Documentation/CONTROL_CENTRE_REVIEW.md>). This supersedes the earlier planning-only status for the foreground control. Direct recording/hardware/device acceptance remains pending.

**25 November S1 update:** App-side navigation and AppIntent metadata are now implemented in an isolated overlay. Two navigation UI journeys and 13 state assertions pass; system gallery/hardware acceptance remains pending. [Current S1 review](</Users/mauve/Library/Mobile Documents/iCloud~md~obsidian/Documents/MyBrainApp/Documentation/VOICE_SHORTCUT_NAVIGATION_REVIEW.md>). The plan below records the earlier checkpoint.

23 November 2026 · Planning only, on `codex/voice-shortcuts-plan`. No shortcut or app feature has been implemented.

**Recording interaction update:** the owner now requests WhatsApp-style Pause/Resume, lock and explicit Save. [Phone recording controls review](PHONE_RECORDING_UX_REVIEW.md). The visible row is Discard · Pause/Resume · Save, with Save ending and saving the recording. Existing system-interruption policy is not silently changed; current app code is unchanged. The owner’s additional typed narration requirements are required/pending, so this recording scope is not final.

**Recommendation:** add an “Open Jot voice capture” shortcut first. Both the Action Button and a Control Centre button would open the same recorder. Unlock if requested, tap Record, then Stop; the existing local save flow remains responsible for preserving audio.

| Entry point | Proposed setup and behaviour |
| --- | --- |
| Action Button | Choose Jot’s shortcut in Settings → Action Button → Shortcut. Opens the recorder; repeated presses return to the existing session. |
| Control Centre | Add Jot’s microphone control from the controls gallery. Opens that same recorder; it does not pretend to show a recording toggle. |

This first increment adds a launch route, **not one-press or locked/background recording**. It is a reviewable step toward CAP-10, not full acceptance of that requirement.

Direct recording from a system control needs a larger reviewed increment: Apple’s `AudioRecordingIntent` requires a Live Activity while recording. Without it, recording stops. [Apple’s requirement](https://developer.apple.com/documentation/appintents/audiorecordingintent).

**Review checkpoints:** foreground shortcut → Control Centre button → direct recording/Live Activity design and implementation → real-iPhone acceptance. Each stops for review. Audio saves locally before transcription; unavailable transcription must never lose the original.

Phone testing remains necessary. Watch, CarPlay, cloud services and new transcription engines are separate. No account, dependency, permission, signing or paid-service change was made.

[Engineering design, test matrix and evidence](VOICE_SHORTCUTS_PLAN.md).

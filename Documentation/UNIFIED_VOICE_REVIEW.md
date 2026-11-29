# Combined voice preview

28 November 2026 · Existing UI retained; MyMind redesign parked. Separate preview only, not integrated into the main app or pushed to GitHub.

## What to review

One preview now combines the phone recorder with shortcut navigation and the actual Control Centre control. Home recording starts immediately; the system entry opens a ready screen before microphone use. Recording supports Pause, paused playback, Resume, confirmed Delete and primary Save.

**Passed:** Debug Simulator build, seven UI journeys and 11 audio-storage checks (18 checks, zero failures). Synthetic audio only. The initial preparation omitted the app’s shortcut source membership; the combined preparer now resolves the app target explicitly. The corrected full focused run passed.

| 1. Add the native control | 2. Start recording |
| --- | --- |
| ![Control gallery](Images/UnifiedVoice/Control-01-Gallery.png) | ![Recording](Images/UnifiedVoice/Unified-01-Record-from-control.png) |
| Choose **Jot Voice Preview**. The older Control Preview is also installed on this disposable Simulator. | Timer and waveform appear; Pause, Delete and Save are available. |

| 3. Pause / play / resume | 4. Save once |
| --- | --- |
| ![Paused controls](Images/UnifiedVoice/Unified-02-Paused-from-control.png) | ![One saved note](Images/UnifiedVoice/Unified-03-One-saved-note.png) |
| Pause freezes recording time; playback and Resume remain available. | One saved audio note appears. Restart/storage checks preserve original bytes. |

| 5. Confirm deletion | 6. Retry a failed save |
| --- | --- |
| ![Delete confirmation](Images/UnifiedVoice/phone-04-confirm-delete.png) | ![Save retry](Images/UnifiedVoice/phone-05-save-retry.png) |
| Keep recording leaves the draft paused; confirmation discards it. | The test deliberately fails the first save; audio/title remain for retry. |

## Open it

In the dedicated Simulator, open **Jot Voice Preview**. Add **Open Jot recorder** under **Jot Voice Preview** from the Control Centre gallery and tap it. Tap Record, Pause, then Save. For Delete, check both Cancel and confirmation. The app’s normal home microphone starts immediately.

The automated run uses synthetic audio, so these screenshots do not prove microphone capture. The source project is `/private/tmp/MyBrainApp-ControlPreview-wlt7xqs1/MyBrainApp.xcodeproj`; rebuild on the existing dedicated Simulator if necessary. The preparation script and README are in the existing voice feature checkout under `Prototypes/UnifiedVoiceIntegration`.

## Still pending

Real microphone capture, paused AAC playback/continuity, physical-phone/Action Button/locked-device acceptance. Existing protective background/interruption auto-save is preserved. Multiple recordings per note and automatic transcription remain a separate reviewed storage/queue proposal. No model, permission, Apple account or service changes were introduced.

## Engineering evidence

- Seven UI journeys: actual native Control Centre add/open/record/pause/save/cold reopen; four phone recorder journeys; two shortcut navigation journeys. All pass on the dedicated iPhone 18 Pro Max Simulator, iOS 27.2.
- Eleven `AudioStorageTests` pass, including original-byte retention and reopening. No storage implementation or model changed.
- Source inventory: 108 original app/test/project files remain identical to preparation-time hashes. Sixteen actual test screenshots retained; four key states inspected visually.
- Result: `/private/tmp/JotUnifiedVoiceFixed.xcresult`; log: `/private/tmp/JotUnifiedVoiceFixed.log`. These are disposable machine-local artifacts. Test preparation: [script](</Users/mauve/.codex/worktrees/voice-shortcuts-plan/MyBrainApp/Prototypes/UnifiedVoiceIntegration/prepare.py>).
- Next proposed checkpoint: review these controls, then a bounded main-app integration. Real microphone acceptance remains a separate gate. No commit or push was made.

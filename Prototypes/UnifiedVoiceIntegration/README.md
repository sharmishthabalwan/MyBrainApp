# Unified voice preview

28 November 2026 · Isolated preparation only; no live project or model change.

Combines the existing phone recording, S1 navigation and native S2 Control Centre overlays over the current source. Uses a separate `local.mybrainapp.unifiedvoice` app and extension, retaining V6. The app source phase is resolved by target identity to avoid relying on project object order.

## Prepare

```sh
python3 Prototypes/UnifiedVoiceIntegration/prepare.py --source "/Users/mauve/Library/Mobile Documents/iCloud~md~obsidian/Documents/MyBrainApp"
```

The JSON result names a new temporary project. `UNIFIED_VOICE_INVENTORY.json` records original source and overlay hashes. Open that project and select MyBrainApp / the disposable Simulator. Display name: **Jot Voice Preview**. Preparation does not build or install it.

## Focused verification

Run these test classes together: `PhoneRecordingUITests`, `VoiceShortcutUITests`, `ControlCentreUITests`, `AudioStorageTests`. The system-control journey adds the real native control, opens the ready recorder, records synthetic audio, pauses/saves once, then checks closed-app opening. The phone journeys cover preview/resume, confirmed discard, failed-save retry and unavailable-preview recovery.

This is fixture verification; actual microphone, paused AAC continuity, physical Action Button/Shortcuts and locked-phone acceptance remain pending. Existing protective background/interruption auto-save is unchanged. Multiple recordings per note and automatic transcription are outside this checkpoint.

Results and screenshots are recorded in the original checkout’s `Documentation/UNIFIED_VOICE_REVIEW.md` after verification. No commit or push is implied.

# Phone audio · owner clarification

25 November 2026 · Supersedes the hold/lock proposal and closes the pending typed-narration question. Implementation is proceeding in an isolated recording overlay; this document does not claim it passes native microphone tests.

## Confirmed interaction

- Tap the home Record option to open and start recording, with normal microphone permission handling. No hold, lock or slide gesture; no second Record tap.
- Show elapsed recorded audio duration and a waveform. Pause acts immediately; paused time must not count as recorded audio.
- While paused, play the captured audio and resume the same draft. Preview must never finalise, overwrite or delete the original just to make it playable. If the native encoder cannot supply a valid paused snapshot, report that limitation honestly and review a safe fallback.
- Delete asks for confirmation. Cancelling preserves the draft and paused state; confirming discards only the unsaved draft.
- The main Record control becomes Save. Save ends and durably commits a new note once; failure retains the audio and stable IDs for retry. Existing interruption/recovery protection must remain visible in the review.
- Saved audio notes remain ordinary editable notes: optional title, editable text, Areas and pinning. Additional audio recordings must be appendable to the same note in the first usable workflow.
- Automatically transcribe saved audio asynchronously when internet becomes available, without blocking local save or note access. Original audio survives transcription failure. A pending/failed result must never look complete or silently replace authored text.

## Current bounded implementation

Tap start, Pause/Resume, elapsed time, guarded paused preview, confirmed Delete and explicit Save are the current controller/UI overlay. Real microphone, paused native AAC snapshot playback, phone locale/offline speech quality and interruptions require separate device evidence. Generated fixtures may demonstrate state/storage, not prove microphone quality.

The shortcut navigation overlay is deliberately different: its first increment opens the ready recorder without automatic microphone start. Direct-start system shortcuts remain a later reviewed Live Activity/capability step.

## Separate storage and transcription checkpoint

The current V6 note has a single optional audio asset. Appending several recordings needs a reviewed ordered attachment relationship, stable per-recording IDs, legacy-note migration and backward-compatible export/restore. Preserve all existing original files, transcript provenance, note IDs, text, timestamps, Areas and pins; no new deletion policy. The isolated controller work does not activate that migration.

The current transcription engine is Apple's installed-assets-only pilot. Internet availability does not authorise model downloads, an AI account or uploading recordings. Before activating automatic work, specify the job queue per audio asset, supported engine/locale, connectivity trigger, retry/cancellation, revision checks and user processing controls. An on-device engine may also process offline when its assets are available; the user's requested reconnect behaviour must remain supported. Any server provider requires explicit review and consent.

Acceptance: record A, pause/play, resume B, Save, reopen and edit text/title; append C without replacing A/B; relaunch and export/restore preserve ordered original bytes; reconnect queues one job per untranscribed asset; failure/retry never duplicates notes or loses audio. These are requirements, not passing results.

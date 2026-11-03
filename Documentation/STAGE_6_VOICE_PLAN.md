# Stage 6 proposal — voice capture

Date: 3 November 2026. The original prototype checkpoints ended at Stage 5. The owner asked to begin Stage 6 while deferring their earlier manual review; this is not acceptance of those earlier stages. This document proposes the next small increment. **Approved on 3 November 2026: the owner replied “start” after reviewing this scope. Stage 6A implementation and its scoped checks are recorded in [the review](STAGE_6A_REVIEW.md), with microphone/device and accessibility limitations. Stage 6B remains separately reviewed.**

## 6A — record, save and play back

Add Record to Library, a recording screen with elapsed time and Stop, a review screen with Play/Save/Discard, and playback in note detail. Title stays optional. Audio-only rows show a recording label/date/duration without inventing a stored title or text body. Existing text notes and Share Sheet behavior stay supported. Search can match a supplied recording title; audio contents are not searchable until transcription exists.

Use Apple's native [AVAudioRecorder](https://developer.apple.com/documentation/avfaudio/avaudiorecorder) and playback APIs. Request [microphone permission](https://developer.apple.com/documentation/avfaudio/avaudioapplication/requestrecordpermission(completionhandler:)) only after Record is tapped; add an honest microphone purpose description. No speech-recognition permission, account, package/model download, cloud call or paid service in 6A. A Simulator-host microphone prompt, if required, is separate and must be handled explicitly.

Initial scope: foreground recording only, proposed ten-minute limit, no pause/resume or background/locked recording promise. Stop on interruption or leaving the foreground and retain what can be finalized for review; report failures honestly. Proposed format is mono AAC in M4A, 48 kHz/64 kbps, subject to actual recorder-format validation. Unsupported recording configurations show an error rather than claiming success. Future transcription can decode/resample the saved original.

## Storage and retention proposal for approval

- Add model V3 with an AudioAsset record: stable asset ID/note ID, relative file path, creation time, duration, codec/sample rate/channels, byte count and checksum. Keep V1/V2 and prove migration preserves existing notes. A note may have empty text only when linked to a verified audio asset; never fill its body with a pretend transcript.
- Keep files in private Application Support under `MyBrain/Audio`, protected until first unlock after restart. Use relative paths; no blobs in Core Data, new App Group, cloud schema or Mac target. The extension remains text/URL only.
- Journal each recording session in a private staging folder before recording begins. On Stop, finalize and validate the file. Publish a complete asset before committing the note/asset records together. Confirm Saved only after both are durable. A database failure keeps the audio and draft for retry; repeated Save uses the same IDs.
- Reconcile staging/journals on launch. Preserve recoverable files and flag incomplete/unplayable captures; never reset the library or silently discard orphaned audio. A recording killed before finalization is not guaranteed playable and must not be reported as saved.
- **Retain saved originals by default, with no automatic deletion in this stage.** Discard requires confirmation and affects only the current unsaved recording. Saved-recording deletion, retention settings and cleanup policies need a later reviewed recovery design. Export/restore remains unimplemented; use synthetic examples.

## Checks I will run

Migration; exact asset bytes/checksum and relationships after reopen; save failure/retry with audio retained; duplicate Save; missing/corrupt asset reporting; interrupted commits and staging recovery; permission-denied/error UI; recording/review/playback navigation; regressions for existing text/search/share paths. Use isolated stores and generated audio fixtures for repeatable tests. A generated fixture verifies storage/playback, not microphone recording. Distinguish actual Simulator microphone results from fixture tests.

Real-phone microphone quality, airplane mode, interruptions and restart remain pending while the owner's Simulator-only preference applies. No offline transcription accuracy claim can come from these checks.

## What the owner will test when ready

1. Tap Record and grant microphone access; speak for about 20 seconds.
2. Stop, play it back, optionally add a title and Save.
3. Open the saved recording from Library and play it again.
4. Stop/relaunch the app and confirm it still plays.
5. Try Discard on a new recording and deny microphone access in a separate permission test. Expect a clear explanation and no false saved note.

The owner may bundle reviews later. Keep earlier-stage acceptance pending; publish the Stage 6A review with actual results and remaining microphone/device limits before handoff.

## 6B — separately reviewed transcription

After 6A review, scope offline transcription and the Apple/Parakeet integration. Preserve the owner's interest in Parakeet; do not silently finalize a different engine. Audio saving/playback must remain independent of transcription success. Reuse the saved originals; show unavailable/error states rather than inventing text. No empty transcriber service is added in 6A. Do not change `work/transcription-comparison` or install/download an engine/model under this proposal.

Sync, live Markdown/Obsidian interoperability, backup/restore, AI enrichment, images, Watch, CarPlay, shortcuts and App Store preparation are outside 6A. This proposal neither removes those PRD priorities nor approves their implementation.

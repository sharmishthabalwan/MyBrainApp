# Multiple recordings and automatic transcription · next checkpoint

25 November 2026 · Concrete proposal for evening review. No live migration, job scheduler, download or provider connection implemented here.

## Result for you

Open any note and add another recording without replacing earlier audio, text or title. Each recording plays separately and shows its own transcription state. Saving stays instant/local; transcription runs asynchronously and retries when the app has a usable engine/connectivity. No conflict-choice screen.

## Storage recommendation

Extend the current single optional audio relationship to an ordered collection of recordings, using each existing AudioAsset UUID and noteID. Add new recordings to the same note ID through the existing writer. Preserve original file paths/bytes/checksums. Migrate a legacy single recording to collection position zero without rewriting its file; text-only notes remain empty collections. Preserve per-asset transcripts: the domain already records audioAssetID and sourceChecksum.

Use the next reviewed model version from the actual integrated V6 baseline, coordinated with the photo/video attachment design. Do not revive the deferred priority/urgency migration or introduce another competing attachment database. Commit note/attachment metadata atomically after publishing a validated original; interrupted appends recover/retry once through stable IDs. Deleting or reordering old recordings is outside this first append checkpoint.

Backups need a new explicitly versioned attachment collection representation while retaining the existing single-audio reader. Fresh restore must preserve ordering, original checksums and transcript provenance. Live Markdown reconciliation must retain all attachment references and recovery copies before audio-bearing notes enter two-way editing.

## Processing recommendation

Use the existing Apple installed-assets engine first; no server upload. Save a durable pending job per `(audio asset ID, source checksum, locale, engine)` in the same persistence boundary. Mark running/succeeded/failed, track attempt IDs, and reject stale results if the source checksum changes. Keep transcripts separate from authored text; manual body edits must survive completion.

Start work after a successful local save, when active and capable. Reconnect/app activation retries eligible pending work without duplicating completed work. Apple on-device processing can run offline when installed assets support the locale; internet alone cannot make unsupported assets/languages available. Do not claim jobs run while iOS has suspended the app. Background scheduling and model-download consent are separate gates. Missing assets show a truthful pending/unavailable state rather than repeatedly retrying or uploading audio.

## Review and acceptance

1. Ordered-audio migration + append/save/relaunch, using synthetic files. Preserve all V6 text/audio/transcripts/Areas/pins, IDs and dates; inject save failure and retry without duplicate attachment or missing original.
2. Audio-note detail + adding a second recording; edit title/body independently. Show screenshots, playback order and cancellation without changing the original note.
3. Versioned export + clean restore, legacy backups and retained journal references. Missing/corrupt assets report an error and preserve recoverable data.
4. Durable automatic queue: local-save-before-job; offline/missing-assets/reconnect; exactly one result per source revision; interrupted-running recovery; no rewrite of authored text; bounded retry and cancellation.
5. Actual iPhone microphone, paused preview/continuity and locale/offline transcription acceptance. Fixtures and Simulator do not establish speech accuracy or background execution.

**Decision for tonight:** approve this storage/queue scope before model or live backup-format changes. A cloud AI service is not required for the proposed first implementation; choosing one would require a separate data-sharing decision.

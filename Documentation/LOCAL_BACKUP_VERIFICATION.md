# Local backup foundation · engineering record

23 November 2026 · Owner approved `PORTABLE_STORAGE_REVIEW.md` and the first local export/clean-restore checkpoint.

## Implemented boundary

`LocalBackup.export` reads a value snapshot through the existing private Core Data writer; a separate file actor writes a unique sibling staging directory, synchronises files/directories and publishes a completed folder by a non-overwriting rename. `complete.json` authenticates no identity; it records the snapshot ID and manifest SHA-256 for integrity/completeness checks. Hashes are not signatures.

`LocalBackup.restore` validates metadata and inventory, checks every included Markdown/audio file, stages original audio, installs all saved database values in one transaction in a fresh staging database, closes it and publishes a new directory. It never replaces, merges into, switches to or deletes the running app library. Publication is same-parent; existing paths and source/destination overlap are rejected. A failure after publication must not cause deletion of a complete destination; retries refuse that existing destination.

The V6 Core Data model is unchanged. `Note`, `Transcript` and transcript status/failure values now support Codable. New `PortablePersistence` shares the existing writer/context; internal validated snapshot helpers are reused. Areas must already be loaded/imported before export, so legacy preferences cannot silently disappear. Explicitly empty catalogues remain empty after restore.

Portable format is `jot.snapshot.v1`, distinct from the earlier `draft-1` documentation fixture and from database V6. Restore accepts only this version. JSON dates use Foundation seconds since 2001, preserving Date's stored Double; Markdown is a readable rendering, not the restore authority. It includes original audio links and saved transcripts. The manifest preserves exact title/content/capturedText, URLs, IDs, dates, revisions/schema versions, capture digest/method/platform, Area IDs/order/names/colours, membership origins, pin state, audio metadata and all transcript records/provenance. Multiple transcript engine/locale combinations are preserved. Pending/running jobs become failed/interrupted while retaining previous text, attempt identity and dates; no recognition starts automatically.

Note-state hashes include note/audio, relevant Area definitions/memberships and transcripts. Pin/Area changes invalidate these without a text revision change. AI write-back is not implemented. The caller must supply a stable library ID; each export gets a new snapshot ID, and restore-source.json preserves both for later integration. User-facing persistent ID management belongs to the upcoming integration checkpoint.

## Verification

Final isolated suite: **69 tests, zero failures** (57 existing, 12 new LocalBackupTests). The complete new suite covers:

- Exact text/whitespace/Unicode/URL, optional title, original capture, pin, Area order/IDs/colours/membership origins, two transcripts and original AAC bytes; remove the source library, clean restore, restart/reopen twice and transcript search.
- Empty library and intentionally empty Area catalogue; missing legacy-Area initialisation; missing source audio.
- Existing destination/replay refusal; corrupt Markdown/audio and absent completion marker; symlink outside snapshot.
- Injected export-publication, restore-commit and restore-publication failures; no published partial result or leftover owned staging directory; successful retry.
- Unsupported format, duplicate IDs, edited metadata with an outdated state hash, and an invalid inventory/path.
- Metadata-only pin and Area changes invalidate the real export's note-state hash without changing text revision/date.
- Nonempty database installation and overlapping source/destination refusal; retryable interrupted transcription retains prior text/audio.

Release Simulator build passed after removing an unnecessary await marker. Tests were not repeated after that no-behaviour cleanup; the release compiler verified it. The final source and isolated copy match, allowing only the harness's bundle/App Group identity replacements. No new UI tests were needed because no app screen changed.

The first compile hit Swift's diagnostic failure on an optional throwing test closure; explicit closure typing fixed it. An expanded test initially tried completing its second synthetic transcript before marking it running; correcting the fixture's lifecycle made it pass. Neither was a successful first-run claim. An initial build was interrupted before any test execution to correct its destination to the isolated bundle; its output was moved out of the checkout. All retained passing test evidence uses the separate app identity.

Evidence: `/private/tmp/MyBrainApp-TranscriptionHarness-kd9w_mz7/BackupAccepted.xcresult` and `backup-accepted.log`. Release log: `/private/tmp/JotBackupReleaseVerified.log`. Actual portable files were retained in `Examples/LocalBackupV1/Snapshot` from XCTest attachments and all completion/file hashes rechecked on the host. Temporary evidence may be removed by the OS.

## Limits and deferred work

This backs up **committed saved notes only**, not editor drafts, recording journals, pending Share inbox items or app settings. A future export UI must disclose pending capture work. No full-device recovery claim is made. Photos/video assets are unimplemented. No encryption/passphrase, account changes, hosted services, dependencies or AI model runs were added.

Limits: 10,000 notes/transcripts/Areas, 100,000 memberships, 32 MiB manifest/per-Markdown file, existing 25 MiB per AAC asset and 1 GiB total audio. These are explicit safety limits, not a scale benchmark. The format retains the currently supported on-device transcript model. Export preflights encoded state size and reads/copies one asset at a time. Source/selected folders must be local and available; file-provider/security-scoped access needs the later folder-delivery review.

Not verified: actual Obsidian UI/YAML round-trip, user-facing export or library switching, physical phone, iCloud delivery/background timing, adversarial concurrent file-provider mutation, process-kill/power-loss durability, large-library performance, external edits/import, AI result application or MCP. Completion/state hashes do not supply future manual-decision provenance or safe automated filing by themselves. Live two-way reconciliation still needs its own implementation and acceptance; immutable backup edits are deliberately rejected.

Official API checks: [Core Data context/save/rollback](https://developer.apple.com/documentation/coredata/nsmanagedobjectcontext), [FileManager non-overwriting move](https://developer.apple.com/documentation/foundation/filemanager/moveitem(at:to:)). No API guarantee about an entire database/file system power-loss transaction is inferred from a passing test.

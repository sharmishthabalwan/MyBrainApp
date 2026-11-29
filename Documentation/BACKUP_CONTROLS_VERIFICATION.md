# Backup controls · verification

23 November 2026. Synthetic content only, iPhone 18 Pro Simulator, iOS 27.2. No physical-device or cloud-transfer claim.

## Changes

- All toolbar opens Backups; native directory picker supplies one-operation security-scoped access. No retained URLs/bookmarks. Documents visibility is enabled; the active V6 database remains private in Application Support.
- Coordinated folder transfer validates declared paths, file sizes and hashes, rejects symlinks/overlapping paths and existing destinations, stages files and publishes completion last. Existing unrelated files remain intact.
- Stable source-library identity and last successful export persist locally. Invalid identity fails rather than silently regenerating.
- Restore uses a fresh private Core Data store and audio vault. Recovered copies/receipts survive relaunch; corrupt receipts are reported without deleting files or hiding healthy copies. Preview cannot edit or adopt a recovered copy.
- Picker cancellation, failures and progress are visible. Successful results scroll into view. External folders are accessed only during their selected operation.

## Passing evidence

| Check | Result and local evidence |
| --- | --- |
| Unit/integration suite | **75 passed**, including six controls/transfer cases. `/private/tmp/MyBrainApp-TranscriptionHarness-p8xkj8am/ControlsFinal.xcresult`; unit suite passed although that combined run's earlier UI checks failed. |
| Complete export/restore UI journey | **Passed** in `/private/tmp/MyBrainApp-TranscriptionHarness-cg65qksr/ControlsPassed.xcresult`: folder export, restored title/body/pin/Area, read-only preview, original library retained, relaunch/history, swipe cancellation and wrong-folder error. Eight retained screenshots came from this passing run. |
| Largest-text accessibility audit | **Passed** in `ControlsScreens.xcresult` in the same harness: contrast, Dynamic Type, hit regions, descriptions and clipping. |
| Pin/search/filter/relaunch regression | **Passed** in `ControlsScreens.xcresult`. Its earlier backup journey failed and was fixed/retested separately above. |
| Standalone folder-picker swipe dismissal | **Passed** in `ControlsDismiss.xcresult` in the same harness. |
| Release Simulator build | **Passed**, `/private/tmp/JotBackupControlsReleasePassed.log`. Built Info.plist confirms Documents sharing/open-in-place enabled. Project and Info plists validate. |

Selected-folder unit coverage checks original synthetic audio bytes and saved transcripts, independent restore, busy-operation suppression, cancellation/failure history, no overwrite, symlink refusal and damaged receipt handling. Recovered audio playback itself was not exercised in this UI journey. Earlier backup-foundation validation remains in [its verification record](LOCAL_BACKUP_VERIFICATION.md).

Files can take tens of seconds to launch in Simulator. The final test waits for the native action control. Its close control was unreliable in automation; cancellation was verified using supported swipe dismissal. This does not establish VoiceOver or direct-close-button acceptance.

## Largest text

| Export and Close | Restore after scrolling |
| --- | --- |
| ![Largest text export](Images/BackupControls/Backup-09-Large-text.png) | ![Largest text restore](Images/BackupControls/Backup-10-Large-text-restore.png) |

## Limits and review gate

No model migration, account/entitlement change, dependency installation, Git commit or push. No automatic schedule, persistent folder access, recovered-library adoption/merge/deletion, live Markdown reconciliation, AI/MCP connection or new media type. Real file-provider/iCloud completion, permissions on a phone, real microphone/transcription and device acceptance remain pending. A local copy succeeding does not prove an iCloud upload completed. Two-way Obsidian remains a first-usable-release requirement unless an accepted Mac alternative replaces it. Stop for owner review.

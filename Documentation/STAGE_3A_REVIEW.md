# Stage 3A — dependable local text saving

Date: 1 November 2026. Status: implemented and simulator-tested; awaiting owner review. Stop before Stage 3B.

## What changed

The approved [storage plan](STAGE_3_STORAGE_PLAN.md) is implemented for typed/pasted text. A new library starts empty. Save writes to a versioned Core Data SQLite store before dismissing the editor. Notes and edits survive app termination/relaunch. Original capture text remains separate from later edited content, with stable IDs, creation/update timestamps, provenance and revisions. Repeated create retries cannot insert duplicates; stale edits fail rather than replace newer content.

A failed save retains the draft and offers Retry. A library-open error offers Try again and disables new capture; it never silently resets or replaces a store. The editor still confirms discard/keep-editing. Only committed notes appear in the Library.

No Share Sheet target, App Group, cloud entitlement, microphone permission, dependency, account or paid-service change was introduced. Apple on-device speech remains the starting choice for a later voice milestone. Search, sync, export/restore and voice are not implemented.

## Owner walkthrough

1. Open `MyBrainApp.xcodeproj` in Xcode. Select **MyBrainApp → iPhone 18 Pro** and press **⌘R**. Normal Run uses your library; automated tests use separate disposable stores.
2. Tap **New note** or the compose icon. Type or paste text and optionally add a title. Tap **Save**.
3. Open the note, tap **Edit**, change it and Save. Try Cancel → Keep editing or Discard changes.
4. Stop the app with **⌘.** in Xcode, then run again with **⌘R**. The saved note and edit should remain.
5. Share any wording, layout or behavior changes before Stage 3B. Use synthetic content until app-level backup/restore is proven. Unsaved drafts are retained while the editor is active, not durably autosaved across app termination.

In Simulator, **⌘K** toggles the onscreen keyboard; your Mac keyboard can also type. If you see the older Preview button, stop and run the updated project again. There is no need to delete/reinstall the app or clear its data.

## Verification

Xcode 27.2 / Swift 6.4.2, iOS 27.2 Simulator on iPhone 18 Pro. Debug build succeeded. **Nine tests passed: seven storage tests and two UI journeys, zero failures** in the final run.

| Evidence | Result |
| --- | --- |
| Disk round-trip and a new repository instance | Exact Unicode, emoji, multiline whitespace, IDs, metadata and edited text preserved. Original capture text stays unchanged. |
| Revisions and duplicate protection | Retry creates one note; conflicting create/stale edit rejected; empty input and missing-note edits create no record. |
| Injected pre-commit failure | Create/edit transaction rolls back; earlier saved content/revision remains; retry succeeds. |
| Invalid SQLite fixture | Open fails and original fixture bytes remain unchanged, rather than being replaced with an empty database. Expected Core Data error logs come from this test. |
| Simulator UI | Actual Paste menu preserves clipboard text; create/edit/discard work; exact edited text remains after app termination/relaunch. |
| Failure UI | Draft retained after injected save failure; Retry saves once. Injected startup error followed by retry restores access to the existing saved note. |
| Visual inspection | Reviewed empty Library, retained-draft save error and note detail after restart. No clipped controls/text observed in those tested screens. |

The UI-test clipboard contents are restored after testing. Test stores have unique IDs and do not reset the normal library. Failure-injection launch flags are Debug-only and require an isolated test-store ID. The unit tests use temporary on-disk stores and clean up only their own fixtures.

Commands are in [README.md](../README.md). Evidence: `/private/tmp/MyBrainApp-Stage3A-tests-v2.log` and `/private/tmp/MyBrainApp-Stage3A-Tests-v2.xcresult`. Seven screenshots were exported to this chat's `stage3a` visualization folder. Temporary test logs/build products may be cleaned up by the OS.

## Limits and next gate

No real iPhone run, actual airplane-mode/device-restart test, disk-full interruption test, migration from an older released model, CloudKit/macOS compatibility test or full accessibility audit has been performed. Storage is configured with after-first-unlock file protection; Simulator checks do not establish physical-device data protection. The current model is V1; automatic lightweight migration is enabled, but future migrations still require fixtures and review. No backup/restore claim is made.

Local saving has no network dependency in the code; network settings were not changed during these tests. Stage 3A does not complete the P0 Share Sheet requirement or the complete first MVP. After review, Stage 3B needs the extension/App Group/signing plan approved and physical-device signing/access verified before CAP-09 acceptance. The read-only signing check found no valid signing identities or physical test phone; this did not block Simulator tests.

The PRD and roadmap edits that predated this task were preserved. No commit or push was made by this work.

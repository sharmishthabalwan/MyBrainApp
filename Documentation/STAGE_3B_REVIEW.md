# Stage 3B — text/URL Share Sheet review

Subsequent owner-requested reading/list corrections are documented in [NOTE_VIEW_REVIEW.md](NOTE_VIEW_REVIEW.md), including clickable inline links and title-optional body previews. The Stage 3B evidence below records the original milestone.

Date: 1 November 2026. Status: approved implementation completed and Simulator-verified; ready for owner review before Stage 4.

## What now works in the tested configuration

Share plain text, a web URL, or combined text/URL through the system Share Sheet to **MyBrain**. Review the content, optionally add a title and Save or Cancel. Save commits a protected capture in the real App Group inbox while the containing app is not running; opening/foregrounding MyBrain imports it into the local library. Original supplied text/URL strings and capture time are preserved separately from later edits. No webpage fetch or AI is involved.

The V1 library migrates to model V2 in its existing private location, adding only the approved optional capture digest field. Existing text notes keep their IDs, content, original capture text, dates and revisions. Repeat imports do not duplicate a capture or overwrite a later manual edit. Conflicting IDs/payloads, corrupt/future-version files, size violations and unsafe file references surface errors rather than being silently discarded. Failed imports retain their queue files; **Retry shared items** retries them while local reading and saving remain usable.

Both targets use the approved `group.local.mybrainapp.preview` entitlement. The extension bundle is `local.mybrainapp.preview.share`; the main app identifier is unchanged. No private-container fallback is used. The Simulator uses locally generated ad-hoc signing/embedded simulated entitlements. No Apple account, signing-team/portal registration, certificate, paid enrollment, external service or package change was made.

UI remains separate from domain/persistence and can be revised later. This milestone does not freeze the page layout or styling. The accepted caption/focus fixes remain intact. Image paste and transcription integrations remain unimplemented; `work/transcription-comparison` was untouched.

## Try it in Simulator

1. Open `MyBrainApp.xcodeproj`, choose **MyBrainApp → iPhone 18 Pro** and press **⌘R**. Keep the main app installed; do not reinstall/delete its data to refresh it.
2. Switch to **Safari in the iPhone Simulator**, open a test webpage, and use **Page Menu → Share** (or the Share button in another Safari layout). In the app row choose **MyBrain**; look under **More** if needed.
3. Review the supplied URL/text, optionally enter a title and tap **Save**. Open MyBrain and confirm the note/source link appears. Stop/relaunch MyBrain and verify it remains.
4. Repeat with text from a host that offers the iOS Share Sheet, or use the test-only host described below. Try **Cancel** and verify no note is added. Safari selected-text behavior and other real host apps still need device validation.

**Synthetic examples only:** app-level backup/export/restore is not implemented yet. Unsaved editor drafts are retained while the editor is active, not autosaved across termination.

## Verification evidence

Xcode 27.2, Swift 6.4.2; iPhone 18 Pro / iOS 27.2 Simulator. **22 distinct tests have passing latest results across focused runs: 14 storage/inbox/provider/migration tests and 8 UI scenarios.** Failed diagnostics below were resolved and their affected checks rerun; this is not a claim that every intermediate suite was green.

| Area | Evidence |
| --- | --- |
| Existing local capture | Seven storage tests plus three editor UI journeys: exact text/paste, save/edit/reopen, empty input, duplicate create/stale edit, discard, retained draft and retry. |
| V1 → V2 | A real V1 SQLite fixture migrates and reopens with preserved text/Unicode, IDs, capture snapshot, dates and revisions; new digest is nil for prior notes. |
| Inbox safety | Two actor writers produce complete files; committed replay is identical; corrupt/oversize entries, mismatching IDs/digests, unexpected names and symlinks are rejected; failed database import keeps the capture. |
| Provider fidelity | Text/URL representations preserve data; duplicate representations of one URL are not duplicated. Images/files and mixed text+image are rejected rather than partially accepted. |
| Real process boundary | A separate test-only host with no App Group or database access presents the actual system Share Sheet. Combined multiline text+URL, text-only Save/Cancel and URL-only capture import while MyBrain was terminated, using a test namespace inside the **real shared group container**. |
| Import error UI | Injected import failure retains the shared item; creating a local note still works; Retry imports it without removing the local note. |
| Safari | Actual Simulator Safari Page Menu → Share → MyBrain → Save succeeds with MyBrain terminated. Reopening MyBrain shows the exact supplied URL. |
| Visual review | Inspected the successful combined multiline/URL extension review screenshot. No clipped controls/content observed in that standard-size configuration. |

Evidence files (temporary):

- `/private/tmp/MyBrainApp-Stage3B-Unit-v1.xcresult`: all 14 unit/storage tests passed.
- `/private/tmp/MyBrainApp-Stage3B-UI-v1.xcresult`: three existing editor tests, text cancellation and URL-only sharing passed; initial combined fixture mismatch was resolved in the next run.
- `/private/tmp/MyBrainApp-Stage3B-Share-v2.xcresult`: updated seven share tests and four host-based Share Sheet scenarios passed; initial Safari locator failed.
- `/private/tmp/MyBrainApp-Stage3B-Safari-v3.xcresult`: corrected Safari scenario passed. The test now uses Safari's observed Page Menu layout rather than assuming a separate toolbar Share button.

The first combined fixture lost a line while supplied as a raw launch argument. The host now receives encoded fixture text and asserts the full decoded source before opening the Share Sheet; the same capture/storage pipeline preserves that checked multiline input. No truncation workaround was added to the product. The corrupt-store unit test deliberately emits Core Data errors; it verifies original fixture bytes are preserved.

The helper app **MyBrainShareHost** is a separate test target, never embedded in the product. It shares only synthetic arguments. Debug end-to-end tests set an expiring group namespace and use isolated library stores; normal MyBrain launch clears that test routing. No test clears the normal library. Test-host identifiers do not grant it access to the App Group.

Build/test commands and helper setup are in [README.md](../README.md). The passing screenshot was copied to this chat's `stage3b/share-review.png` visualization artifact. Temporary logs/results may be removed by the OS.

## What has not been established

No physical iPhone signing/provisioning, real-device airplane mode/restart, actual disk-full/kill-during-write test, full host-app/provider matrix, full accessibility audit or app-level clean export/restore has been verified. Some boundary/failure cases are injected unit tests, not real storage exhaustion. Offline saving has no network dependency in product code; network settings were not changed during tests. No claim of full CAP-09/public-release acceptance is made until the device gates pass.

The read-only signing check found no valid signing identities. Account/portal or paid-program steps require separate authorization; none were performed. Native CarPlay remains entitlement/eligibility-gated and is not part of this implementation.

## Documentation-only product update

At the owner's request, PRD v0.4 adds **SYNC-09 / section 4.6.1**, two-way editable Markdown-folder/Obsidian-vault interoperability. It reuses existing SYNC-04/05/06 export, snapshots and restore, adds external-edit reconciliation and conflict/data-loss criteria, and distinguishes live files from historical backups. The roadmap adds its architecture/reconciliation review. Priority/release gating and file-primary versus database-mirroring/CloudKit ownership remain open; no interoperability storage change was implemented. Existing CarPlay eligibility and other priorities were preserved.

## Next review

Review the Share Sheet flow and request UI/behavior changes. Stage 4 is local keyword search and accessibility. Image attachments, voice, live Markdown interoperability and broader sync/backup remain separate reviewed increments. No commit or push was made.

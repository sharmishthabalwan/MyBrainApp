# Stage 3 — durable text and Share Sheet capture

Date: 1 November 2026. Status: owner explicitly approved Stage 3A on 1 November 2026. Local schema/saving implementation is complete with nine passing Simulator tests; see [Stage 3A review](STAGE_3A_REVIEW.md). Stage 3B was subsequently approved and implemented; see [Stage 3B review](STAGE_3B_REVIEW.md). This document records the earlier storage proposal. Stage 2 screens are accepted as the starting point; voice stays deferred, using Apple on-device transcription first with a replaceable engine.

## Recommendation in plain English

Keep the main library in a local Core Data database. When sharing from another app, save a complete capture into a small protected inbox first. The main app imports it the next time it opens. This lets sharing succeed without launching MyBrainApp and avoids having two processes edit the same database. Neither path needs internet.

Implement in two reviewable increments: **3A: dependable in-app text saving**, then **3B: Share Sheet capture and import**. CAP-09 remains required for the complete first MVP; 3A alone does not complete Stage 3. Stop after 3A for review before adding extension capabilities.

## 3A — proposed model and behavior

Use a versioned `MyBrainModel` Core Data model and SQLite store under the app's Application Support directory. Keep access behind a note repository and keep Foundation-only domain values separate from SwiftUI/Core Data objects. No network, third-party package or CloudKit capability.

Initial Note fields:

| Field | Meaning |
| --- | --- |
| id | Locally generated stable UUID; reused for retries and later imports. |
| title, content | Optional title and current user-authored plain text. Preserve exact whitespace/Unicode; only use a trimmed copy for empty-input validation. |
| capturedText, sourceURLsJSON | Original capture snapshot and exact supplied URL strings, kept separately from later manual edits. Empty URL array for normal in-app text. No webpage fetch or normalization. |
| createdAt, updatedAt | Capture and last successful edit timestamps. Capture date stays unchanged during editing. |
| captureMethod, sourcePlatform | `text` or later `shareSheet`, and originating platform. Standard paste inside the editor remains part of text capture; do not inspect the clipboard in the background. |
| revision, schemaVersion | Integer counters initially 1; revision advances only after a successful edit. |

Persisted fields use optional values or defaults compatible with future CloudKit modeling; enforce required IDs/content/timestamps in application logic. No uniqueness constraints. No relationships or unused voice/AI entities yet. The schema is provisional until CloudKit/macOS validation; do not describe sync as ready.

The app is the database's sole writer. Serialize writes through the repository. Create retries keep the same ID; updates require the expected revision and show a conflict rather than overwrite a newer edit. Commit the store before reporting Saved or dismissing the editor. On failure, roll back that transaction, retain the draft and offer retry. If startup fails, show retry/error UI; never silently create a replacement empty store or reset user data. Start a new library empty, without turning preview examples into real notes.

Enable model versioning and supported lightweight migrations; if a future migration fails, preserve the store and report it. Use platform file protection (`completeUntilFirstUserAuthentication`) for the store directory and SQLite sidecars, with explicit failure if protection cannot be established. No export/backup or recovery guarantee yet; synthetic data only. No deletion feature in this increment.

## 3B — proposed inbox and extension design

Add a Share extension for text, URL and combined input, with Review, Save and Cancel. Configure the same App Group on both targets only after signing/capability review. Resolve its container at runtime; never substitute a private path if group access fails.

Write a versioned JSON envelope per transaction containing capture ID, captured time, exact source text/URL strings, optional title, editable note text and provenance. Use coordinated file access and an atomic commit with file protection. The final filename is the capture ID. A repeated Save for that transaction must preserve an identical committed envelope, not overwrite a different payload. Disable Save while committing. Complete the extension request only after the protected final file has been written and verified; an error retains input and offers retry. Cancel before Save creates no final capture. Never launch the containing app to finish saving.

The main app imports on launch/foreground through the same serialized repository. Use capture ID as note ID; fetch before inserting. Existing identical capture metadata means already imported, even if its current note text has since been edited. Conflicting IDs/payloads produce a visible import error. Remove an inbox file only after database commit. A crash after commit/before cleanup replays without duplicates. Corrupt/unknown-version files remain available for diagnosis/retry; they are not silently discarded. Concurrent captures use distinct files; the extension never writes the main SQLite store.

Proposed limits: up to 1 MiB UTF-8 text and 10 HTTP(S) URLs, each at most 16 KiB UTF-8, with a 2 MiB encoded envelope ceiling. No truncation: explain unsupported, empty or oversized payloads before Save. Do not load arbitrary files/images or fetch URLs. Resolve duplicated provider representations without losing supplied text or intentionally distinct URLs. Review exact activation/provider handling against actual Safari and text-host payloads during 3B.

## Verification and review gates

- **3A:** on-disk repository tests for exact Unicode/multiline round-trip, IDs/dates/revisions, duplicate create retry, conflicting edit, injected save/load failures and reopening a new repository instance; simulator UI tests for create/edit, Cancel, empty content, failed-save draft/retry and app termination/relaunch. Build and run with no network dependency. Real-device airplane-mode/restart testing remains separate.
- **3B:** inbox tests for supported/unsupported payloads and limits, repeat Save, partial writes, corrupt envelopes, import replay, edited-note replay, failure/retry and concurrent capture/import; simulator Safari and text-host Share Sheet checks with app terminated. Real-device host apps, airplane mode, restart, interruption and signing must pass before claiming CAP-09 acceptance.
- **Later:** local keyword search/accessibility is Stage 4; broader acceptance is Stage 5. Full backup/restore, voice, sync, AI and native Mac remain later milestones.

## Prerequisites checked

The iPhone 18 Pro simulator is booted with iOS 27.2. The owner reports iOS 26.7.1 on iPhone 15 Pro Max; physical-device testing remains unverified. No valid code-signing identities were found, and no physical phone is listed by `devicectl`. This does not prevent implementing/testing local saving in the Simulator. Device signing and App Group configuration still need verification before 3B/device acceptance; no account settings, paid enrollment, identifiers or entitlements have been changed.

## Why review is requested

[AGENTS.md](../AGENTS.md) requires: “Present a plan and obtain review before ... data model/migration changes ... permission changes”. The approved implementation plan also reserves review of the specific Share Sheet persistence design. This document makes that design concrete. Recommendation: approve 3A's local schema now, implement and review dependable text saving, then separately approve 3B's App Group/signing changes.

Official references: [Core Data models for CloudKit](https://developer.apple.com/documentation/coredata/creating-a-core-data-model-for-cloudkit), [App Groups](https://developer.apple.com/documentation/xcode/configuring-app-groups), [shared-data coordination](https://developer.apple.com/documentation/technologyoverviews/shared-data). Implementation must verify exact API contracts using the installed SDK and current official documentation.

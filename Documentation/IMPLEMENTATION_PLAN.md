# First native iPhone MVP — implementation proposal

Status: awaiting owner approval. Date: 1 November 2026. No app implementation is authorized yet.

Based on the [draft PRD](../personal_knowledge_app_requirements_and_roadmap.md), especially sections 2, 4.1, 4.5, 5, 6 and 9. This is a small text-first prototype, not the full PRD M0/M1 or public release. Deferred P0 requirements remain in scope for later milestones.

## User experience

Capture typed or pasted text, save it offline, find it in a newest-first library, open it and edit it. Local keyword search covers title and body. Explicit Save confirms durable storage; failure keeps the editor open with its draft intact and a retry action. Closing an unsaved editor requires a discard/save choice.

Initial SwiftUI screens:

1. **Library:** newest-first note previews, search field, New Note action, useful empty and no-results states.
2. **Note detail:** readable original text, date and Edit action.
3. **Editor:** optional title, plain-text body, standard paste, Save and Cancel. Reuse for creation and editing. Prevent empty submissions and duplicate saves.

Use system navigation, text controls, Dynamic Type and accessible labels. No account, onboarding, settings tab or permissions are needed for this slice.

## Recommended storage

Use **Core Data with a local SQLite store**, following the PRD recommendation. Keep storage access behind a small note repository so screens do not depend on storage internals. Separate plain Swift note values, persistence and SwiftUI presentation within one project; no package proliferation or third-party dependencies.

Start with a versioned Note schema: stable UUID, optional title, original content, creation/update timestamps, capture source/method and revision counter. Generate IDs locally; preserve them across future export/sync. Validate mandatory content and identity in app logic; design persisted attributes with CloudKit-compatible optional/default values. Do not enable CloudKit or create its container yet.

Apple documents that CloudKit-backed Core Data models cannot use uniqueness constraints, and relationships must be optional and have inverses. Apply these constraints when designing the model; validate actual sync and macOS compatibility in a later reviewed prototype. Source: [Apple: Creating a Core Data Model for CloudKit](https://developer.apple.com/documentation/coredata/creating-a-core-data-model-for-cloudkit).

Keep the store in Application Support. Treat a save as complete only after the persistent store accepts it. Version the model from the start; do not reset the store to resolve migrations. Add focused persistence tests using an on-disk temporary store, not only an in-memory substitute.

## Preserve future options

| Future capability | Boundary to preserve now; implementation deferred |
| --- | --- |
| Voice capture | Text capture uses a common save path and capture-method field. Later recordings/transcripts become separate assets linked by note ID; audio must survive transcription failure. Use logical IDs and relative asset paths. |
| CloudKit | Stable IDs and compatible schema, isolated storage, versioned migrations. Later validate container setup, history, deduplication, conflicts and recovery before enabling sync. Local operation never waits for cloud work. |
| AI enrichment | Keep original content and revision separate from derived results. Later processing runs after local save, uses explicit consent and rejects stale results. No provider/API keys or network work now. |
| macOS | Share domain/storage code without UIKit dependencies; keep device-specific UI and file-location decisions separate. A native Mac target and CloudKit compatibility proof remain pending. |
| Portable recovery | Keep IDs/timestamps/schema explicit for later Markdown + JSON export/restore. Do not claim backup exists before a clean restore is tested. |

Do not add placeholder services, empty entities, cloud entitlements or unused framework integrations just to anticipate these features. No deletion until its recovery policy is reviewed. Tags, collections, pins, graph, voice, sync, AI and companion apps remain deferred.

## Review checkpoints

| Checkpoint | Deliverable | Acceptance evidence |
| --- | --- | --- |
| 2. Native shell | Xcode project, Library/Detail/Editor navigation using disposable previews | Confirm installed iOS runtime and boot a simulator; build and launch; owner reviews screens before persistence work |
| 3. Durable capture | Local schema, repository, create/paste/save/list/detail/edit | Storage tests; exact text survives termination/relaunch and edits; failed saves retain draft and show retry; no-network capture check |
| 4. Search and accessibility | Keyword filtering, empty/error states and accessible controls | Title/body matches, no matches, edited results, Dynamic Type and VoiceOver checks |
| 5. Acceptance | Reviewable MVP and actual build/test instructions | Offline create/edit/search/relaunch walkthrough; real iPhone airplane-mode check if available; remaining risks recorded |

Stop after each checkpoint for owner review. Record actual results separately for builds, simulator tests and real-device tests. Use synthetic notes until recovery is proven. Select minimum iOS version after checking the owner's iPhone OS; the installed SDK version alone does not determine the deployment target.

## Tool recheck and local baseline

- Xcode **27.2**, build **27B52**, selected at `/Applications/Xcode.app/Contents/Developer`.
- Swift **6.4.2**: version and execution smoke check passed. Git **2.54.0** works.
- iOS **27.2 SDK** and Simulator SDK are installed. Simulator service responds outside the restricted sandbox. At this check, only the **watchOS 27.2 runtime** and Watch devices are installed; no iOS runtime/iPhone simulator is available. Downloads are being completed by the owner. No simulator boot or app build has been tested.
- Initial project setup committed locally as `a2b4706`. No remote, push or app code. Git author settings are repository-local using the supplied email.
- Before checkpoint 2: recheck completed iOS download, boot an iPhone simulator, agree minimum iOS target and obtain approval of this plan. Real-device access/signing remains unverified.

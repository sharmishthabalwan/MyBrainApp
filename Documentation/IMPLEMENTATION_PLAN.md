# First native iPhone MVP — implementation proposal

Status: Stage 6A recording/save/playback is implemented for review, 3 November 2026; see [Stage 6A review](STAGE_6A_REVIEW.md) and the [approved plan](STAGE_6_VOICE_PLAN.md). Latest results: 34 unit/integration tests and nine selected UI journeys pass using generated audio; the Release Simulator build passes. Real microphone/permission/device validation and one large-text contrast audit finding remain open. Stage 5 Safari automation is also unresolved. Earlier owner acceptance is pending. Stop before 6B transcription or other unapproved capabilities.

Based on the [draft PRD](../personal_knowledge_app_requirements_and_roadmap.md), especially sections 2, 4.1, 4.5, 5, 6 and 9. This is a small text-first prototype, not the full PRD M0/M1 or public release. Deferred P0 requirements remain in scope for later milestones.

## Scope reconciliation with PRD v0.3

The updated PRD and roadmap add P0 CAP-09 text/URL Share Sheet capture to the first iPhone MVP. Preserve supplied URLs and text, stable transaction IDs and capture provenance. It belongs to checkpoints 3 and 5; checkpoint 2 remains Library/Detail/Editor using disposable content. Later P1 cards, annotations, images, rediscovery and voice shortcuts do not expand checkpoint 2.

Before checkpoint 3, review a specific extension persistence plan: App Group/signing prerequisites; shared store versus durable inbox and idempotent import; cross-process concurrency; schema/source-URL fields; data protection, migrations and payload limits; retries, interrupted writes and real host-app tests. Do not change entitlements or implement that schema without this review. Final MVP acceptance includes CAP-09; the text-only prototype alone is insufficient.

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
| 3. Durable text/URL capture | After storage/entitlement plan review: local schema, repository, text editing and CAP-09 Share Sheet extension | Storage and cross-process tests; exact text/URL survives relaunch; failed saves retain input; retry/idempotency, cancel and offline host-app tests |
| 4. Search and accessibility | Keyword filtering, empty/error states and accessible controls | Title/body matches, no matches, edited results, Dynamic Type and VoiceOver checks |
| 5. Acceptance | Reviewable MVP and actual build/test instructions | Offline create/edit/share/search/relaunch walkthrough; real iPhone airplane-mode, host-app Share Sheet and restart checks required for CAP-09 acceptance; remaining risks recorded |

Stop after each checkpoint for owner review. Record actual results separately for builds, simulator tests and real-device tests. Use synthetic notes until recovery is proven. Owner reports iOS 26.7.1 on iPhone 15 Pro Max. Use a provisional iOS 18 minimum for the shell, whose basic SwiftUI APIs do not require the latest OS. Only the installed iOS 27.2 simulator is tested at this stage; older OS and physical-phone behavior remain unverified. Revisit deployment requirements when voice and extension APIs are selected.

## Tool recheck and local baseline (historical setup checks)

- Xcode **27.2**, build **27B52**, selected at `/Applications/Xcode.app/Contents/Developer`.
- Swift **6.4.2**: version and execution smoke check passed. Git **2.54.0** works.
- iOS **27.2 SDK** and Simulator SDK are installed. Simulator service responds outside the restricted sandbox. At this check, only the **watchOS 27.2 runtime** and Watch devices are installed; no iOS runtime/iPhone simulator is available. Downloads are being completed by the owner. No simulator boot or app build has been tested.
- Initial project setup committed locally as `a2b4706`. No remote, push or app code. Git author settings are repository-local using the supplied email.
- Before checkpoint 2: recheck completed iOS download, boot an iPhone simulator, agree minimum iOS target and obtain approval of this plan. Real-device access/signing remains unverified.

# Working roadmap and setup record

Date: 1 November 2026. Status: proposed scope, awaiting owner review.

Update: setup committed locally as `a2b4706`. Xcode 27.2 is now installed and selected; iOS Simulator downloads remain pending. See the [implementation plan](IMPLEMENTATION_PLAN.md) for the current tool recheck and proposed storage/screens. The setup evidence below records the original checks.

## Relationship to the draft PRD

The [original PRD](../personal_knowledge_app_requirements_and_roadmap.md) remains unchanged and authoritative as a draft product vision. Its M0–M6 gates cover a much larger dependable release. Today's proposal is a deliberately limited iPhone prototype, not completion of M0 or M1. Deferrals do not remove P0 requirements.

The PRD's broad M0 includes CloudKit/macOS, speech, Watch and CarPlay feasibility. Proposal: approve a local text-only slice before completing that broader discovery. Keep persistence provisional until the CloudKit/macOS prototype validates it; do not promise a production-ready sync schema.

## Smallest realistic MVP for today

A native SwiftUI iPhone app with typed/pasted plain-text notes, explicit local save, a newest-first list, note detail/editing and local keyword search. Saved notes must survive app termination and relaunch without internet. Empty, saving, saved and error states must be understandable; failed saves must retain the user's draft. Test only with disposable synthetic data until backup/restore is proven.

Proposed technology: SwiftUI and a small local Core Data store, with stable UUIDs, creation/update times and a documented initial schema. Keep the persistence boundary separate from UI. Final choice and minimum iOS version require review against installed SDKs and the intended iPhone's actual OS. No third-party packages are needed for this proposed slice.

Defer deletion until recoverability is defined; it is not essential to this first slice. Also defer voice/transcription, tags/collections/pins, AI, backlinks/graph, CloudKit, backup/restore, Watch, CarPlay, native Mac and iPad-specific layouts. These remain part of the larger roadmap. This prototype has no verified recovery or cross-device access, and must not be used as the sole store of valuable notes.

Delivery today depends on full Xcode, an installed iPhone Simulator runtime and review turnaround. A same-day finish is a target, not a guarantee.

## Review checkpoints

Stop after each checkpoint and wait for owner review. Checkpoint 1 is complete; planning is authorized, and implementation awaits approval.

| Checkpoint | Deliverable for review | Evidence required |
| --- | --- | --- |
| 1. Setup (current task) | Local Git, ignore rules, shared instructions, scoped plan and prerequisites | PRD unchanged; created files inspected; tools checked; no application code or remote |
| 2. Buildable iPhone shell | After approved tool setup: minimal native screen and agreed navigation/OS target | Xcode/SDK versions recorded; iPhone Simulator boots; app builds and launches; screenshot or live demo |
| 3. Durable text capture | Create by typing/paste, save locally, list, detail and edit | Persistence integration checks; create/edit without network, terminate and relaunch, verify exact saved content; test failed-save handling |
| 4. Find and review notes | Local keyword search, clear empty/error states, basic accessibility | Known search matches/no matches, edits reflected in results, Dynamic Type and VoiceOver spot checks |
| 5. MVP acceptance | Reviewable build, actual build/test instructions and remaining-risk record | Repeat offline create/edit/search/relaunch on simulator; real iPhone check if available; owner walkthrough and changes recorded |

Simulator checks cannot prove real-device airplane-mode behavior, signing readiness or speech capability. Real-device results must be separately recorded. No feature is currently implemented or tested.

## Setup evidence

| Item | Observation | Status |
| --- | --- | --- |
| Starting folder | One Markdown PRD; no source or existing project instructions | Inspected |
| Git | Apple Git 2.54.0 responds; folder initially not a repository and not inside one | Initialized locally on branch `main`; Git status succeeds |
| Swift | Apple Swift 6.4.2 version command succeeds | Execution smoke check prints `Swift runtime OK`; not an iOS build |
| Developer selection | `/Library/Developer/CommandLineTools` | Command Line Tools selected |
| Xcode | `xcodebuild -version` fails because full Xcode is not selected; no Xcode found in checked Applications locations or Spotlight | Full Xcode not found; iOS build blocked |
| iOS Simulator | `xcrun --find simctl` and device/runtime listing fail: utility unavailable | Not currently usable; no runtime or boot verified |
| Device/signing | No device or signing setup tested | Unknown; needed for a real iPhone run |

Swift's first execution attempt was blocked by the sandbox's default module-cache location. Retest uses a temporary writable cache; this changes no installed tool configuration. Xcode discovery checks covered `/Applications`, the user's Applications folder, mounted volumes (limited depth) and Spotlight; they cannot exclude every arbitrary installation path.

## Decisions for the owner

1. Approve or adjust the text-only MVP and checkpoint sequence. Recommendation: prove dependable local text capture first; add voice in a later reviewed increment.
2. Xcode installation is now complete; the owner is finishing the iOS Simulator download. Verify an iPhone simulator can boot before implementation. No installation, download or developer-directory change was performed by the agent.
3. Before implementation, confirm the actual iOS version on the intended iPhone (the PRD names iPhone 15 Pro Max) and whether it is available for testing. Choose the minimum deployment target from verified SDK/device information.

Audio retention, speech languages, AI consent/provider, collection rules, sync/recovery policies, licensing and commercial direction remain open in the PRD. They do not block reviewing a local text-only prototype. No paid developer enrollment or service purchase is authorized or assumed.

## Later product gates

- Complete the PRD's broader M0: persistence/CloudKit/macOS compatibility and device speech feasibility; investigate Watch/Siri and CarPlay limits without promising support.
- Complete dependable capture and organisation (PRD M1), then sync/export/restore (M2).
- Add opt-in asynchronous intelligence (M3), gated companion capture (M4), desktop/iPad experiences (M5) and release readiness (M6).
- Revisit estimates after each verified checkpoint. Record architecture and test details only as decisions become concrete.

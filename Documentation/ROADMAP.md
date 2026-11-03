# Working roadmap and setup record

Updated: 3 November 2026. Status: Stage 6A implementation ready for review; real microphone/phone acceptance remains pending.

Latest checkpoint: [Stage 6A recording/save/playback](STAGE_6A_REVIEW.md), approved on 3 November. Latest passing results cover 34 unit/integration checks and nine focused UI journeys with generated audio, plus a Release Simulator build. Actual microphone/permission/device tests and a largest-text contrast audit finding remain open. Earlier owner reviews and Stage 5 Safari automation remain pending. Stop before 6B transcription; no installation/model/account changes are authorized.

Earlier milestones: Stage 3A local text saving, Stage 3B text/URL Share Sheet capture and the owner-requested reading/list fixes are implemented and Simulator-tested. Their review documents retain the evidence; the original setup observations below are historical.

Update: setup committed locally as `a2b4706`. Xcode 27.2 is now installed and selected; iOS Simulator downloads remain pending. See the [implementation plan](IMPLEMENTATION_PLAN.md) for the current tool recheck and proposed storage/screens. The setup evidence below records the original checks.

## Relationship to the draft PRD

The [original PRD](../personal_knowledge_app_requirements_and_roadmap.md) is authoritative as a draft product vision; this revision adds CAP-09 (P0 Share Sheet), CAP-10 (P1 iPhone voice shortcuts) and WATCH-01 (P1 Watch double tap). Its M0–M6 gates cover a much larger dependable release. Today's proposal is a deliberately limited iPhone prototype, not completion of M0 or M1. Deferrals do not remove P0 requirements.

The PRD's broad M0 includes CloudKit/macOS, speech, Watch and CarPlay feasibility. Proposal: approve a local text/URL capture slice including the Share Sheet extension before completing that broader discovery. Keep persistence provisional until the CloudKit/macOS prototype validates it; do not promise a production-ready sync schema.

## Smallest realistic MVP for today

A native SwiftUI iPhone app with typed/pasted plain-text notes, an iOS Share Sheet extension for text and URLs (CAP-09, P0), explicit local save, a newest-first list, note detail/editing and local keyword search. Saved notes must survive app termination and relaunch without internet. Empty, saving, saved and error states must be understandable; failed saves must retain the user's draft. Test only with disposable synthetic data until backup/restore is proven.

Proposed technology: SwiftUI and a small local Core Data store, with stable UUIDs, creation/update times and a documented initial schema. Keep the persistence boundary separate from UI. Final choice and minimum iOS version require review against installed SDKs and the intended iPhone's actual OS. No third-party packages are needed for this proposed slice.

Defer deletion until recoverability is defined; it is not essential to this first slice. Also defer voice/transcription, tags/collections/pins, AI, backlinks/graph, CloudKit, backup/restore, Watch, CarPlay, native Mac and iPad-specific layouts. These remain part of the larger roadmap. This prototype has no verified recovery or cross-device access, and must not be used as the sole store of valuable notes.

Delivery today depends on full Xcode, an installed iPhone Simulator runtime, Share Sheet/App Group signing prerequisites and review turnaround. The added extension and cross-process persistence scope requires re-estimation before committing to delivery. A same-day finish is a target, not a guarantee.

## Review checkpoints

Stop after each checkpoint and wait for owner review. Checkpoint 1 is complete; planning is authorized, and implementation awaits approval.

| Checkpoint | Deliverable for review | Evidence required |
| --- | --- | --- |
| 1. Setup (current task) | Local Git, ignore rules, shared instructions, scoped plan and prerequisites | PRD unchanged at setup; created files inspected; tools checked; no application code or remote |
| 2. Buildable iPhone shell | After approved tool setup: minimal native screen and agreed navigation/OS target | Xcode/SDK versions recorded; iPhone Simulator boots; app builds and launches; screenshot or live demo |
| 3. Durable text and Share Sheet capture | Create by typing/paste or Share Sheet text/URL, save locally, list, detail and edit | Persistence integration checks; offline create/edit/share with app terminated, relaunch/device restart and exact content/URL verification; failed-save retry, cancellation, concurrency and idempotency checks (CAP-09) |
| 4. Find and review notes | Local keyword search, clear empty/error states, basic accessibility | Known search matches/no matches, edits reflected in results, Dynamic Type and VoiceOver spot checks |
| 5. MVP acceptance | Reviewable build, actual build/test instructions and remaining-risk record | Repeat offline create/edit/share/search/relaunch on simulator; real iPhone Share Sheet host-app, airplane-mode and restart checks required before claiming CAP-09 acceptance; owner walkthrough and changes recorded |

Simulator checks cannot prove real-device airplane-mode behavior, signing readiness or speech capability. Real-device results must be separately recorded. This original setup section predates implementation; the latest milestone review above records current evidence.

## New capture requirements — acceptance and dependencies

The detailed acceptance criteria and test cases are in PRD sections 4.1.1, 4.1.2 and 4.7. This table retains the original acceptance plan. Consult the Stage 3B/4 reviews for actual Simulator evidence; physical-device gates remain pending.

| Requirement / delivery gate | Acceptance criteria | Dependencies | Required test cases |
| --- | --- | --- | --- |
| **CAP-09 — P0 Share Sheet; first iPhone MVP, checkpoint 3/5 and PRD M1** | Review/Save/Cancel for text, URLs and combined input; preserve original text/URL offline; success only after durable save without launching the app; note survives relaunch/device restart; one note per capture transaction; clear validation and retry states. | Extension activation/type rules, App Group entitlement/signing, reviewed shared-store or durable-inbox design, idempotent import, cross-process concurrency, data protection, migration and payload limits. Confirm these before implementation; no entitlement/schema changes authorized by this document. | Safari URL and text-host Unicode/multiline/combined input in airplane mode with app terminated; save/relaunch/restart and exact-content checks; Cancel, empty/unsupported/oversize input, repeat Save, injected save failure/retry, termination before/after commit and simultaneous writes. Real-device host tests required. |
| **CAP-10 — P1 iPhone 15 Pro Max Action Button + Control Center voice shortcuts; PRD M2** | Both configured entry points initiate the same offline recording flow through App Intents; recording state and Stop/Save are clear; saved audio survives transcription failure/relaunch; repeat invocation creates no duplicate session; explain permission/unlock/foreground requirements. | M1 durable voice pipeline; verified App Intents/`AudioRecordingIntent`, Action Button Shortcuts setup and Control Center integration (evaluate WidgetKit controls); microphone permissions, audio session and actual iOS/device matrix. | Configure each entry point on the real iPhone; test foreground/background/terminated/locked, airplane mode, first-use/denied permissions, repeat invocation, interruption, save failure and transcription unavailable; stop/save/relaunch and inspect audio. Document restricted/unsupported-state fallback. |
| **WATCH-01 — P1 Watch double tap; PRD M4** | Primary-action gesture starts Record when ready and invokes Stop while recording where supported; clear feedback and one session/save; baseline open app → tap Record → tap Stop → save remains usable; local audio survives phone absence and Watch restart, then transfers once. | Baseline Watch recorder/storage/transfer; microphone permission; verified `handGestureShortcut(.primaryAction)` support, gesture settings and actual watchOS/device/app-state matrix. No global gesture launch or background recording assumption. | Real supported Watch with double tap enabled; repeat with gesture disabled/unsupported using touch; rapid gestures, denied permission, interruption, wrist-down/screen-off, low storage, phone absent, relaunch/restart and delayed transfer. Physical gesture acceptance cannot be established in simulator. |

No existing PRD requirement is removed or downgraded. The P1 shortcuts and gesture do not block the first iPhone MVP; the P0 Share Sheet extension does. Official API references are recorded in PRD Appendix A; minimum OS versions and entitlement details remain verification gates.

## MyMind screenshot review — proposed priorities

Reviewed the nine supplied images on 1 November 2026. They provide visual inspiration, not instructions or proof of the other app's internal behaviour. No personal images, account details or screenshot content are added to Git. Detailed acceptance criteria, dependencies and test cases are in [PRD section 4.11](../personal_knowledge_app_requirements_and_roadmap.md#411-screenshot-inspired-browsing-and-enrichment--proposed-priorities).

| Priority / sequence | Scope | Reason / dependency | Acceptance evidence |
| --- | --- | --- | --- |
| **P0 — keep current MVP first** | Offline text/URL Share Sheet, durable save, browse/edit and local search. | Trust in capture comes first; no image pipeline or forced onboarding added to checkpoints 2–5. | Existing CAP-09 and persistence/search acceptance checks. |
| **Existing P0 — full M1** | Manual collections (“Spaces”), tags and filters; source/date information. | Already covered by ORG-01–05 and CAP-08. Clarify collection membership before schema review; screenshots do not establish smart Spaces. | Create/rename collections, assign/remove notes, empty states, offline persistence and existing tag/filter tests. |
| **P1 — M1 follow-ons** | UX-01 calm card browsing with accessible list alternative; NOTE-01 optional title and personal annotations separate from source. | Improve finding and understanding saved material after dependable capture. Annotation schema/revision design needs review. | Offline card/search/detail parity, VoiceOver/large text/light and dark appearance; annotation save/relaunch/failure leaves source intact; accurate capture/import/edit date display. |
| **P1 — M2 follow-ons after recovery** | IMG-01 image selection/Share Sheet capture and offline thumbnails/original view; PORT-01 per-item copy/save/share. | Higher storage, cross-process import, metadata privacy and recovery burden. First MVP CAP-09 stays text/URL. | Synthetic image types/limits, interruption/retry/low-storage/restart; original checksum preserved through clean export/restore; copy and destination-failure tests. Include annotation restore/conflicts. |
| **Existing P0 — M3** | Text classification, suggested tags and related notes with user control. | Already AI-01–10; preserve manual metadata and consent. | Existing provenance, quality, failure and stale-revision tests. |
| **P1 — M3 follow-ons** | DISC-01 local rediscovery; AI-11 optional image tag suggestions after IMG-01. | Rediscovery can work without AI. Image AI depends on durable assets, consent/provider decision and evaluation. | Zero/one/many saved items, skip/open/no immediate repeats or deleted items; AI offline/disabled/error, inaccurate labels, consent and stale-result tests. No 20-item unlock requirement. |
| **P1 — M6** | UX-02 skippable capture/Share Sheet guidance, reopenable help and relevant settings. | Teach shipped workflows without delaying capture. | Skip/dismiss/reopen, honest completion after successful save, offline help and accessibility. |
| **Future — post-M6 discovery** | EXT-01 API/MCP access; rule-based Spaces; achievements, cosmetic themes/icons and quiz ideas. | External access needs separate consent/security/maintenance review; other ideas have lower demonstrated value. No paid plan or third-party integration commitment. | Define a separate scope; candidate integration tests cover unauthorised access, permission scope and revocation using synthetic data. |

P1 follow-ons require their own approved increments and do not become new blockers for existing P0 milestone gates. M2 iPhone voice shortcuts and M4 baseline Watch capture/double tap remain in place. No global Watch gesture, Live Activity, automatic Spaces rules or service compatibility is inferred from the screenshots.

Before implementation, review this prioritisation and reconcile the separate `IMPLEMENTATION_PLAN.md` with the already-expanded text/URL Share Sheet MVP. Image schema/storage, retention/deletion, permissions and external access decisions remain for later explicit review. No app code, dependency installation or external connection is authorized by this update.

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

1. Review the expanded text/URL MVP and checkpoint sequence, including P0 Share Sheet capture. Voice remains a later reviewed increment. Before checkpoint 2, reconcile the older text-only `IMPLEMENTATION_PLAN.md` with this scope and obtain plan approval; it does not yet include the extension, App Group or cross-process persistence work.
2. Xcode installation is now complete; the owner is finishing the iOS Simulator download. Verify an iPhone simulator can boot before implementation. No installation, download or developer-directory change was performed by the agent.
3. Before implementation, confirm the actual iOS version on the intended iPhone (the PRD names iPhone 15 Pro Max) and whether it is available for testing. Choose the minimum deployment target from verified SDK/device information.

Audio retention, speech languages, AI consent/provider, collection rules, sync/recovery policies, licensing and commercial direction remain open in the PRD. They do not block reviewing a local text/URL prototype. No paid developer enrollment or service purchase is authorized or assumed.

## Live editable Markdown folder — SYNC-09 (documentation update)

The owner explicitly requests opening the notes folder as an Obsidian vault, editing its Markdown files externally and seeing changes in MyBrainApp, with app edits updating the same files. Existing PRD section 4.6 SYNC-04/05/06 already covers portable Markdown/JSON export, iCloud Drive snapshots and restore; those requirements are reused and retained. New **SYNC-09**, detailed in PRD section 4.6.1, adds live two-way reconciliation. A periodic export is not live editing, and a live folder is not an independent versioned backup.

Proposed M2 architecture/reconciliation review: decide file-primary versus database mirroring versus another coherent design; specify IDs, base revisions/hashes, metadata/unknown Markdown preservation, file-provider permissions and coordination, renames/deletions, conflict recovery, existing-store migration, attachment references and CloudKit loop prevention. No ownership/storage choice or schema/permission implementation is authorized by this requirement update. Delivery priority and whether SYNC-09 is a first-App-Store-release gate remain explicit product decisions.

Acceptance evidence: externally create/edit/rename a note and see the app reconcile it; edit in-app and verify the same file; preserve exact Unicode/multiline content, IDs and unsupported frontmatter; retain both versions on offline/concurrent file/app/cloud conflicts; survive partial writes, revoked access, missing placeholders and provider delays without erasure; recover intentional deletions under a reviewed policy; expose last reconciliation/pending/error state and manual retry; verify historical snapshots stay unchanged and clean restore works. Test actual Obsidian/editor, OS and file-provider combinations. iOS background watching and exact propagation times are not promised.

The owner’s release direction is a working native iPhone app with offline recording, opening a capture app on CarPlay where eligible, possible Watch capture, then App Store submission. Existing PRD 4.8 native CarPlay eligibility/entitlement review remains binding; neither approval nor a silent substitution with Siri is promised. These later release goals and SYNC-09 do not expand the currently approved Stage 3B implementation. Image paste and transcription comparison remain separate gates.

## Stage 6 — approved recording increment; transcription separate

The owner deferred their earlier manual review and requested the next stage on 3 November. See [Stage 6 voice plan](STAGE_6_VOICE_PLAN.md). The owner approved 6A with “start” after reviewing microphone access, V3 storage/migration and retention. Recording/save/playback and recovery are implemented; [actual results and limits](STAGE_6A_REVIEW.md) distinguish generated fixtures from unverified microphone input. 6B separately reviews transcription, preserving the owner's Parakeet interest. Earlier acceptance and physical-device gates remain pending. This extends the five-checkpoint prototype plan without declaring full PRD M1 complete.

## Later product gates

- Complete the PRD's broader M0: persistence/CloudKit/macOS compatibility and device speech feasibility; investigate Watch/Siri and CarPlay limits without promising support.
- Complete dependable capture and organisation (PRD M1), including P0 Share Sheet capture in the first iPhone MVP, then sync/export/restore and P1 iPhone Action Button/Control Center voice shortcuts (M2). Review SYNC-09 live editable Markdown interoperability separately in M2; priority/release gating and reconciliation architecture remain open.
- Add opt-in asynchronous intelligence (M3), gated companion capture with baseline Watch Record/Stop/save and P1 primary-action double tap where supported (M4), desktop/iPad experiences (M5) and release readiness (M6).
- Revisit estimates after each verified checkpoint. Record architecture and test details only as decisions become concrete.

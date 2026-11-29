# Canonical project instructions

These are the shared project instructions for Codex, Claude and Cursor. Keep tool-specific entry points as references to this file, not copies of these rules.

## Read before working

1. Read this file, `README.md` and `Documentation/ROADMAP.md`.
2. Read the relevant parts of `personal_knowledge_app_requirements_and_roadmap.md`; read the whole PRD when first joining the project. It is a draft PRD and long-term roadmap, not blanket permission to implement it.
3. Inspect relevant existing files and local changes before editing. Future architecture records and decision records must be read when relevant; they do not exist yet.

The owner's explicit task and approved review scope govern execution. Do not silently drop or change PRD priorities. Conflicts between a proposal and product intent require review.

## Current boundary

The owner manually reviewed Stage 3A and authorized the editor fixes in `Documentation/EDITOR_REVIEW.md`; these are implemented and verified by three focused Simulator UI tests. The owner explicitly approved `Documentation/STAGE_3B_DESIGN.md`: its local Share Sheet/App Group changes, replay-protection field and V1→V2 migration are implemented and Simulator-tested. The owner accepted the reading/list fixes and authorized Stage 4 on 2 November 2026: offline title/body keyword search and accessibility improvements are now implemented and Simulator-verified in `Documentation/STAGE_4_REVIEW.md`. The owner authorized Stage 5 on 3 November 2026 and chose Simulator checks only: verification is now recorded in `Documentation/STAGE_5_REVIEW.md`: 34 automated scenarios pass, Safari capture/search/relaunch passed direct verification, and one Safari keyboard-focus automation test remains unreliable. Stop for owner review before another feature milestone. Physical-device acceptance remains deferred. Stage 6A was subsequently approved as described below. Signing-team/account changes remain unauthorized. PRD v0.4 SYNC-09 live editable Markdown interoperability is documentation-only; do not choose or implement its storage architecture yet. Apple account/portal changes and paid enrollment are not authorized. Current UI remains revisable. Owner-requested inline link/title-optional reading/list fixes are implemented and recorded in `Documentation/NOTE_VIEW_REVIEW.md`; no storage or permission changes were needed. Image paste remains unsupported; `Documentation/IMAGE_PASTE_PROPOSAL.md` is a separate schema/scope proposal, not authorization. Do not change `work/transcription-comparison` as part of this task. A subsequent milestone requires the owner's authorization; completing one checkpoint does not authorize the next.

## Stage 6A approved scope

On 3 November the owner deferred manual review of earlier stages, requested an upfront explanation before every increment, reviewed `Documentation/STAGE_6_VOICE_PLAN.md` and explicitly replied “start.” This approves 6A local recording, save, playback and recovery, the V3 audio-asset model/migration, microphone purpose/permission flow and retaining saved originals without automatic deletion. This increment is implemented and documented in `Documentation/STAGE_6A_REVIEW.md`: 34 unit/integration checks and nine focused UI journeys pass with generated audio; actual microphone/permission/device validation and one large-text contrast finding remain open. Stop for owner review before 6B. Earlier acceptance and physical-device gates remain pending; Simulator-only and no-install/account-change constraints remain in force. Use synthetic audio for automated tests; clearly distinguish fixture checks from actual microphone and phone tests. Stage 6B transcription and changes to `work/transcription-comparison` remain outside scope. Before each increment explain scope, exclusions, engineering checks and the owner's test steps.

## Stage 6B approved scope and shared-file boundary

The owner read `Documentation/STAGE_6B_ENGINE_REVIEW.md` and approved the Apple-first, installed-assets-only pilot and V4 transcript design. No model download, third-party engine installation, server fallback or new permission is authorized. The owner then instructed: “Let it finish first; continue separate work” while the other chat edits screens/project files. Build and verify separate transcription components without changing those shared files or activating V4 in the live app until that checkpoint is finished. A temporary build/test copy of the merged PR #1 baseline, with a separate Simulator bundle ID and App Group, may validate the components without modifying the live library. This supersedes the earlier statement that all 6B implementation is outside scope; the approved plan and this coordination boundary govern. Do not recommit or merge the other chat's unfinished changes. Actual phone recognition/offline quality remains deferred. Record the foundation results and pending integration in `Documentation/STAGE_6B_FOUNDATION_REVIEW.md`.

The browsing UI checkpoint finished before integration resumed on 12 November. The approved transcription pilot is connected to note detail, the existing writer and search. See `Documentation/STAGE_6B_INTEGRATION_REVIEW.md` for verification and the owner walkthrough. Real-device acceptance remains deferred.

## Stage 7A approved scope

On 13 November the owner authorized the reviewed manual Areas increment in `Documentation/STAGE_7A_AREAS_PLAN.md`. The V5 model imports existing Area definitions and supports multiple manual assignments, Area lists/counts and combined filtering. See `Documentation/STAGE_7A_AREAS_REVIEW.md` for verification. Manual tags and automated filing remain separate checkpoints. Pinning follows the Stage 7B approval below.

## Stage 7B approved scope

On 19 November the owner requested continuation of the reviewed pinning plan in `Documentation/STAGE_7B_PINNING_PLAN.md`. This covers the V6 pin field, saved pin/unpin actions, pinned-first ordering on All and preserving search/filter behavior. Reviews should show real Simulator screenshots of each step with short captions and a brief verification summary. Use disposable content in these captures.

## Inline editing and pin placement refinement

On 19 November the owner explicitly requested tap-to-edit saved notes, save on Back, a top-right icon-only pin, separate pinned/regular card groups ordered by latest text edit, inline Area selection and no Unsorted label on home cards. This is authorized UI work using the existing V6 model. The burger menu remains deferred. The owner also authorized one parallel agent to prepare the next checkpoint; `Documentation/STAGE_7C_PRIORITY_URGENCY_PLAN.md` is a proposal, not approval for V7 migration. Keep UI reviews visual with real Simulator screenshots and short captions. See `Documentation/INLINE_EDITING_REVIEW.md` for this refinement's results.

The owner subsequently deferred priority and urgency: pinning is sufficient for now. Do not implement their proposed V7 upgrade. The current request is to discuss the next phase and storage choices before deciding scope; it does not authorize backup, sync, live Markdown or another storage implementation.

On 19 November the owner required two-way Obsidian editing for the first usable release, as the MacBook desktop route. A low-effort Mac app may be considered instead, but has not been selected and must support Areas, pins and adding photos, videos and audio. Do not silently cancel SYNC-09 or assume a multi-day Mac build is authorized. `Documentation/DESKTOP_ACCESS_DECISION.md` records the comparison; storage, attachment and platform implementation still need a concrete reviewed scope.

The owner then agreed to proceed with the bounded Mac feasibility check, conditional on preserving periodic portable iCloud/Markdown exports and folder/MCP access for external AI reflection and categorisation. `Documentation/PORTABLE_DATA_AI_PLAN.md` records the checkpoints. Do not interpret this as permission to connect AI accounts, upload notes, install dependencies, implement a complete Mac app or migrate storage without a reviewed design. Export alone is not a safe AI write-back path or a replacement for SYNC-09.

On 23 November, “Okay, lets continue” advanced the next documented checkpoint: `Documentation/PORTABLE_STORAGE_REVIEW.md` and `Documentation/PORTABLE_STORAGE_CONTRACT_DRAFT.md` propose a database-backed reconciled vault and safe AI result contract. Synthetic fixture consistency checks are recorded in `Documentation/PORTABLE_EXAMPLE_CHECKS.md`. This is a review artifact, not implementation approval. Obtain owner review before exporter/restore, storage schema or reconciliation changes. Keep the first usable release's two-way Obsidian requirement visible.

## Local backup and clean restore approved scope

On 23 November the owner replied “Approved” to the database-backed folder direction and first local export/clean-restore checkpoint. This authorizes the implemented `LocalBackup`/`PortablePersistence` foundation, Codable saved data, immutable portable files and restoration to a new staging library, with disposable Simulator verification. No V6 migration or running-library replacement was needed. See `Documentation/LOCAL_BACKUP_REVIEW.md` and `Documentation/LOCAL_BACKUP_VERIFICATION.md`: 69 tests pass, including 12 new backup cases, and the Release Simulator build passes. Actual generated synthetic exports are retained for review. This supersedes the preceding proposal-only boundary for this first checkpoint only; iCloud delivery, folder permissions, export/restore UI, live Obsidian reconciliation, AI write-back/MCP, media expansion and a full Mac app remain separate reviewable increments. Do not claim those integrations or physical-device acceptance. Stop for review before proceeding.

## Backup controls and selected-folder delivery approved scope

On 23 November the owner replied “Looks good. Move to next” after the local-backup foundation review. The explained increment authorises native export/restore controls, one-operation system folder access, Documents visibility, stable identity/history and durable separate read-only recovered libraries. See `Documentation/BACKUP_CONTROLS_REVIEW.md` and `Documentation/BACKUP_CONTROLS_VERIFICATION.md`: 75 unit/integration tests, four focused Simulator UI checks across runs and a Release build pass. No V6 migration or active-library replacement. This supersedes the earlier UI/folder-access deferral for this checkpoint only. Real iCloud delivery, phone acceptance, persistent bookmarks/schedules, active-library adoption/merge/deletion, live Obsidian reconciliation and AI/MCP remain separate. SYNC-09 is still required for the first usable release unless an accepted Mac alternative replaces it. Stop for owner review before another increment.

## Two-way vault design review

On 23 November the owner accepted backup controls and requested the next stage. `Documentation/OBSIDIAN_EDITING_REVIEW.md` and `Documentation/OBSIDIAN_RECONCILIATION_DESIGN.md` refine SYNC-09 as the next design checkpoint. They propose a bounded isolated document codec/pure reconciliation planner first, with no live-library mutations, schema upgrade, retained folder bookmark or account changes. This is a proposal for owner review, not approval to implement all listed checkpoints. Preserve the accepted database-plus-folder direction and separate immutable backups. Review durable journal, recovery, UI and permissions before integration. Stop for review at this checkpoint.

## Isolated vault foundation approved scope

On 23 November the owner replied “Sounds good. Lets move to next stage” to the bounded codec/pure-planner proposal. That foundation is implemented without live-library or Xcode-project linkage. See `Documentation/VAULT_FOUNDATION_REVIEW.md` and `Documentation/VAULT_FOUNDATION_VERIFICATION.md`: 42 isolated Swift checks and the iOS 18 minimum-target source type-check pass. Supported YAML is intentionally bounded; unknown values are preserved opaquely. Scan inputs/availability flags and protected-state tokens need trusted adapters before integration. Conflict alternatives currently live in returned values, not a crash-safe journal. No live schema/bookmark/permission change is approved. The next checkpoint is durable journal/recovery and UI/permission design review, before a disposable linked-vault pilot. Stop for owner review; SYNC-09 remains required for the first usable release.

## Vault recovery/UI design checkpoint

On 23 November the owner accepted the isolated foundation and requested the next stage. `Documentation/VAULT_RECOVERY_REVIEW.md` and `Documentation/VAULT_RECOVERY_DESIGN.md` are the resulting design artifacts: private file-backed journal alongside V6, observed-state restart recovery, generation-safe connection and conflict previews. They propose an isolated journal/fake-store build first; implementation, live repository adapter, retained bookmarks and UI integration remain review gates. No migration is proposed for this journal foundation. A later text-only disposable pilot does not remove full SYNC-09/media and phone acceptance requirements. Stop for review of the bounded journal/fake-store scope before implementation.

## Automatic latest-edit policy · owner override

On 23 November the owner explicitly required the latest version from any editor to win, without a conflict-resolution experience. `Documentation/LATEST_EDIT_POLICY.md` governs: automatically select the newest complete note state using recorded source edit times and deterministic tie/fallback rules; privately retain losing versions before replacement. Do not implement a conflict inbox/comparison/Use-Jot/Use-Obsidian/Keep-both flow. Reobserve/reselect stale plans automatically; corrupt input and access problems remain visible errors, never deletion. Offline clock/mtime limits must be disclosed honestly. This overrides earlier manual-resolution proposals and preferences, not the live-integration approval boundaries. The existing isolated planner still returns internal conflicts and lacks the new selector; do not claim this behaviour is implemented. Next journal proposal must cover ordering, replay and retained-version recovery. Stop after this documentation revision.

## Latest-edit recovery implementation approved scope

On 23 November the owner authorised continuing implementation after the automatic-latest-edit policy. The isolated private journal/selector and fake-store runner are implemented in `App/Interoperability/VaultRecovery.swift` and `VaultJournal.swift`, not linked into the running app. See `Documentation/RECOVERY_JOURNAL_REVIEW.md` and `Documentation/RECOVERY_JOURNAL_VERIFICATION.md`: 51 recovery checks (including 12 abrupt-process exit/reopen cases), 42 foundation regression checks and iOS 18 recovery source type-check pass. No migration, live library, bookmark or production adapter is active. Source-time ordering is best effort; replaced inputs remain private and no conflict-choice UI is authorised. Next increment is a disposable linked-library/conditional repository/folder-status integration, requiring owner review before activation.

The owner also explicitly requested parallel agents/work on separate branches: photo/video plan (subsequently approved for isolated implementation with defaults 10 photos per note and 60-second video, both configurable), Action Button/Control Centre plan, and a car voice-only conversational capture prototype. Their managed worktrees/branches remain separate from this source checkout. This is an explicit exception to the default no-delegation/no-extra-checkout rule for those tasks only; do not merge/recommit unrelated work. Car scope is greeting→offline voice capture, Pause/Resume, immediate Stop/save and confirmed Discard; eligibility, real microphone/voice engines and car UI remain separately unverified.

## Phone recording UX reference · pending addendum

On 23 November the owner reviewed the Action Button/Control Centre plan and requested a WhatsApp-like phone recording flow: start from the microphone, show duration/waveform, slide up to lock, pause/resume, paused playback, confirmed discard and Save instead of Send. The main visible action row should remain Discard / Pause-or-Resume / Save; Save ends and commits the note, with no inferred fourth permanent Stop control. Keep gesture/tap/accessibility paths consistent and prevent accidental save/discard on release. Do not infer a blanket change to interruption auto-save or original-audio retention. `PHONE_RECORDING_UX_REVIEW.md` in isolated branch `codex/voice-shortcuts-plan` holds the draft. The supplied video’s extracted audio is silent (native decoded PCM all zero); no narrated instructions were heard. The owner chose to type additional requirements; that addendum is pending. Do not implement this revised phone UI or call its scope complete before incorporating the addendum. No source app/model changes were made by this reference review. Media UI work continues independently in its isolated preview build.

## CarPlay screens · explicit continuation

On 24 November the owner objected that CarPlay app/widget screens had not been built despite implementation authorisation and instructed continuation. Native CarPlay scene/template and WidgetKit UI plus a clearly labelled isolated native preview are now the authorised checkpoint on `codex/car-capture-feasibility`. Do not stop at another flow-only foundation. Eligibility gates actual car microphone/runtime/release, not writing/rendering reviewable UI. Keep recording unavailable until truthful capability checks pass; no account/portal/signing-team/paid-service changes. Deliver screenshots, target builds and exact review/run instructions; distinguish native iPhone preview, WidgetKit rendering, real CarPlay environment and actual microphone/voice-engine evidence. `Documentation/WORKSTREAMS.md` is the owner’s navigation index; `Documentation/CARPLAY_REVIEW_GUIDE.md` is the stable CarPlay review entry point. The native UI checkpoint is now implemented: standalone Jot Car Preview app + real WidgetKit extension + genuine CPVoiceControlTemplate scene, Debug/Release builds pass and one Simulator UI journey passes with eight actual fixture-preview screenshots. Primary review is `Documentation/CARPLAY_UI_REVIEW.md` on the car branch. This is not a real CarPlay-host, widget-gallery, microphone or voice-engine validation. Stop for visual review before another car milestone.

## Working agreement

- The owner is a product manager. Do technical work yourself and explain outcomes, trade-offs and blockers briefly in plain English.
- Work in small, reviewable increments. Before each implementation checkpoint, state its scope and how it will be verified. Stop for review at its end.
- All project documentation must be Markdown (`.md`). Keep the PRD at its current root location unless explicitly authorized to move it.
- Do not delete or overwrite pre-existing files without explicit authorization. If an authorized task requires editing an existing file, preserve unrelated content and changes; ask if permission is unclear.
- Do not install tools or dependencies, incur costs, change paid services, publish, push to GitHub or configure a remote without approval. Do not create commits unless asked.
- Use this checkout; do not create extra worktrees or delegate to agents unless asked.
- Read only relevant files. Avoid broad exploration and repeated rewrites. Inspect Git changes before reporting completion.
- Never add secrets, personal notes, recordings, exports, signing material or production credentials to Git. Use synthetic fixtures.

## Engineering principles for later authorized implementation

- Prefer native Swift/SwiftUI. Core Data is the PRD's provisional persistence recommendation; confirm its local schema and record the choice before implementation. CloudKit/macOS compatibility remains unvalidated until prototyped.
- Save locally before optional work. Core capture and search must not depend on a network or proprietary account.
- Preserve original content. AI must not silently rewrite it; audio must survive transcription failure when voice is introduced.
- Keep stable IDs, timestamps, schema versions and persistence boundaries explicit. Avoid premature package/module proliferation.
- Verify current Apple API availability, deployment targets and entitlement rules against official documentation when selecting or implementing them. Do not invent API contracts or infer capabilities from device names.
- Present a plan and obtain review before large refactors, data model/migration changes, CloudKit schema changes, permission changes, deletion policies or audio retention changes.
- Run the narrowest meaningful checks. Persistence needs restart/relaunch verification; export needs restore verification; voice needs real-device locale/offline tests. Do not claim a feature works without evidence.
- Clearly distinguish source inspection, successful build, simulator test and real-device test. Report failures and untested behavior honestly.
- Record decisions and changed scope in relevant Markdown documentation. Keep deferred PRD requirements visible.

## Checkpoint report

Briefly report what changed, what was tested (and result), blockers, decisions needed and the next proposed checkpoint. Wait for review before continuing.

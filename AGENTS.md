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

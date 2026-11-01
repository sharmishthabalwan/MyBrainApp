# Canonical project instructions

These are the shared project instructions for Codex, Claude and Cursor. Keep tool-specific entry points as references to this file, not copies of these rules.

## Read before working

1. Read this file, `README.md` and `Documentation/ROADMAP.md`.
2. Read the relevant parts of `personal_knowledge_app_requirements_and_roadmap.md`; read the whole PRD when first joining the project. It is a draft PRD and long-term roadmap, not blanket permission to implement it.
3. Inspect relevant existing files and local changes before editing. Future architecture records and decision records must be read when relevant; they do not exist yet.

The owner's explicit task and approved review scope govern execution. Do not silently drop or change PRD priorities. Conflicts between a proposal and product intent require review.

## Current boundary

Setup is complete; the current task is tool verification and implementation planning only. Read `Documentation/IMPLEMENTATION_PLAN.md` for the latest proposal. Do not create application code. Stop for approval of the plan before starting checkpoint 2. A subsequent milestone requires the owner's authorization; completing one checkpoint does not authorize the next.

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

# Stage 7C proposal · Priority and urgency

19 November 2026 · **Deferred by the owner.** Pinning is sufficient for now; do not implement priority, urgency or the proposed V7 upgrade. The proposal below is retained for possible future review.

The next small organisation checkpoint is manual **High priority** and **Urgent** flags. This follows Areas and pinning without adding AI, accounts or downloads. The current checkpoint's inline editing, pin placement and Area bubbles remain separate UI work.

## What changes for you

- Tap a saved note's priority or urgency controls directly. Choose Normal or High priority, and turn Urgent on or off. Changes save locally, with a visible retry if saving fails.
- Cards show small High priority and Urgent markers only when active. Normal notes gain no extra labels.
- Add High priority first and Urgent first to the existing sort choices. Pinned notes remain together above other notes on All; the chosen sort applies within each group. Priority/urgency ties use latest edited first. Latest edited first remains the default, as requested in the current UI review.
- Existing text search, type filters and Area filters keep working with every sort. Sort choice survives relaunch; Reset restores the default.

## Requirements to reconcile

The [original PRD](../personal_knowledge_app_requirements_and_roadmap.md), ORG-02, asks for free-form tags with add, rename and remove. The newer [screen requirements](../notes-app-requirements-v1.md), sections 2.3 and 4.2, use “tags” for Areas, priority and urgency. This proposal follows that newer structured meaning for this checkpoint; it does **not** mark the original free-form-tag requirement complete or remove it. Whether arbitrary labels are still wanted remains an owner decision before that work is scheduled.

Priority means importance; Urgent means time-sensitive. This checkpoint uses the owner's manual choices. Goal-based scoring, automatic tagging, daily learning, background schedules and AI services remain later proposals.

## Proposed storage change

Review a V7 model before implementation. Existing notes start Normal and not urgent. Add priority and urgency values plus a separate source and change timestamp for each. Untouched defaults have no source; an explicit user choice records `user`, including changing back to Normal or clearing Urgent. That distinction lets future AI respect a deliberate correction.

Use the existing local writer and save each value with its provenance atomically. A failed save preserves the last saved value and allows retry. Metadata timestamps stay separate from content revisions; changing these flags does not rewrite body text, recordings, transcripts, Areas or pin state. Proposed metadata-only changes do not move a note in latest-edited text order.

Area membership provenance already needs its own reconciliation before automated filing; this increment must not pretend that adding priority provenance makes all AI override rules complete. No model/provider installation, permissions or signing changes are included.

## Checks and visual review

Dependencies: finish the current editing/pinning checkpoint, then approve this schema and behaviour proposal.

Verify with disposable notes:

1. Migrate a V6 library, and check supported older migrations: text, Areas, pins, transcripts and original audio survive; new values use their defaults.
2. Set, clear and relaunch both flags. Explicit Normal/off choices retain user provenance. Inject a failed save and verify retry without partial metadata changes.
3. Check both new sorts, date ties, pinned groups and combined search/type/Area filtering. Include no matches and Reset. Original content revisions and audio bytes remain unchanged.
4. Capture actual Simulator screenshots of note controls, card markers, priority ordering and urgent ordering, with short captions. Include large text and accessible control labels in focused UI verification.

Stop at this review. Simulator results will not establish physical-device acceptance. Backup/export/restore and broader M1 acceptance remain pending roadmap work.

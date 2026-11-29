# Two-way vault reconciliation · proposed contract

**23 November policy update:** [Latest edited version wins automatically](LATEST_EDIT_POLICY.md), with private recovery copies and no conflict-resolution UI. This supersedes earlier manual conflict-choice proposals below; existing implementation/test evidence remains historical.

23 November 2026 · Follows approved database-plus-folder direction, PRD §4.6.1/SYNC-09 and the [portable contract](PORTABLE_STORAGE_CONTRACT_DRAFT.md). This refines the live-vault checkpoint; it does not re-open or replace the approved backup implementation.

The owner subsequently approved the isolated codec/planner only. See [foundation results and limitations](VAULT_FOUNDATION_VERIFICATION.md). All integration/journal/permission gates below remain separate.

## Current implementation boundary

The V6 database stores editable title/body, immutable captured text, stable IDs, original audio, transcript records, pins and Area memberships. Text revision does not cover every metadata change. `LocalBackup` renders Markdown including appended audio/transcript sections and validates exact snapshot bytes on restore. Those files are immutable recovery artifacts, not writable live documents. Do not use their restore validator as a live importer, or absorb rendered transcript/media sections into the editable body.

## Identity and document rules

- Separate live format `jot.vault.v1`; separate library/vault UUIDs and root marker. Never initialise from a snapshot root, nest backups/live roots, or adopt an arbitrary existing vault without a preview. Initial pilot targets a new empty dedicated folder. Existing-vault adoption is a later explicit step.
- Notes live initially at `Notes/<UUID>.md`. Filename never supplies an optional title. Persist file identity by `jot_id`, not path. Renames/moves inside the root retain identity; Jot follows the recorded path and does not rename other notes or rewrite links on its own. External links resolve normally in Obsidian; Jot may show unsupported wiki-link syntax as source.
- Frontmatter owns `jot_format`, `jot_id`, `jot_library_id`, editable `title`, `areas` and `pinned`. Document body is editable Markdown only. Protected media/transcript records are in separate sidecars/files, referenced through relative paths; their display text is not concatenated into the body. Source/capture history stays immutable.
- Support ordinary Obsidian scalar/list YAML representations of owned properties. Preserve unknown frontmatter, comments, ordering and body bytes through a lossless document representation; modify only supported owned fields. Reject duplicate keys, invalid types, aliases/tags or unsupported constructs affecting owned values with a visible exception, never partially rewrite. Preserve unfamiliar properties opaquely. Do not treat JSON encoding of backup frontmatter as proof of Obsidian round-trip compatibility. No dependency installation is authorised.
- Markdown content is source text. Existing plain-text editing must retain exact syntax. Import/format handling cannot flatten links, tables, HTML or code blocks. Rendering improvements need separate UI review; unsupported source remains readable/editable as source.
- Area names resolve through a durable stable-ID/name catalogue. Known unambiguous names map to existing IDs; new names require a create-Area preview. Rename ambiguity, duplicate names and missing catalogue create review items. Empty title remains empty; missing owned properties on an identified note are ambiguous and require review. Explicit `areas: []` and `pinned: false` are intentional changes.
- New external Markdown without an ID is an import candidate: preview title/body/Areas; assign one ID only on acceptance, preserving unknown properties. Duplicate/changed IDs or wrong library identity are exceptions. Deletion/missing files never implies automatic purge. No retention duration or destructive resolution is selected here.

## Three-way decision

Persist the last agreed base per note, including complete semantic state, raw document bytes/hash, protected asset/transcript references, path and catalogue mapping. Local text revision alone and filesystem timestamps cannot establish agreement. Unknown document fields are included in comparisons and preserved.

| Compared with agreed base | Planned action |
| --- | --- |
| Neither side changed | No write. |
| Only Jot changed | Prepare file update against the observed file hash. |
| Only vault changed | Validate, then prepare database update against current complete local fingerprint. |
| Both now agree exactly | Advance base without duplicating. |
| Both changed differently | Retain local, external and base versions; create one durable conflict record. No automatic field merge in first pilot. |
| No reliable base, duplicate identity or unavailable/invalid input | Block that note; show review/retry. Do not infer deletion or overwrite. |

Planner output is a proposal, not mutation. Revalidate inputs immediately before applying any action. Conflicts need explicit Keep Jot / Use Obsidian / Keep both review; preserve alternatives before resolution. Repeated scans of the same conflict must not create repeated copies. New incoming bytes must be retained if an unresolved conflict changes again.

## Durable application design gate

A file-provider read plus write is not a cross-device transaction. Coordinate local access, compare current hashes, write via atomic staged replacement, then verify observed bytes. An external editor can race; retain observed inputs and detect changes again on subsequent scans. Do not promise provider-wide compare-and-swap.

Before integration, specify/test a private transactional journal with operation IDs, local expected-state tokens, old/new file bytes, incoming source bytes, pending writes and acknowledgements. Crash recovery must distinguish planned, database-committed, file-written and acknowledged work. Advance the agreed base only after the intended local/file states are verified; replay must be idempotent. Pending local edits survive folder outages and app restart. An in-memory planner alone cannot satisfy these guarantees. Durable journal/schema and UI details require the next review; no V7 migration is approved by this design checkpoint.

Only one linked vault per library initially. CloudKit remains deferred and must enter this same conflict protocol before activation; no independent sync writer. Historical snapshots stay unchanged and continue to support clean restore.

## Permissions, files and limits

A later Connect vault action will request a directory and retain a local bookmark, with Disconnect/reselect and visible pending/error status. This expands the backup checkpoint’s one-shot access and requires reviewed integration. Foreground/manual Refresh is the baseline; no guaranteed background interval or iCloud delivery time. Apple documents [directory selection, bookmarks and coordinated scoped access](https://developer.apple.com/documentation/uikit/providing-access-to-directories).

Constrain enumeration to the authorised root; ignore `.obsidian`, tool configuration, temporary files and unrelated non-note files. Never execute document instructions/plugins. Reject symlinks and escaping relative media paths. Missing placeholders, provider errors and partial scans cannot become deletion. First foundation limits: 10,000 notes, 2 MiB per note, 64 KiB frontmatter, 100 MiB aggregate note input and bounded nesting; oversize/unsupported input is retained untouched and surfaced, not truncated. Protected assets retain the existing backup validation limits; replacing/importing media bytes is outside this foundation.

## Build/review checkpoints

| Increment | Dependencies and acceptance |
| --- | --- |
| **Next: isolated document codec + pure planner** | No live database/folder linkage, bookmarks or downloads. Synthetic local files only; compile/test separately. Exact Unicode/multiline/empty-title round-trip, supported YAML lists/checkboxes, unknown properties/comments, syntax retention, explicit clears, Areas ambiguity, new file preview, rename/move identity, duplicates, unsafe paths, size bounds, conflict decision matrix and replay-stable proposal IDs. No media imports or live asset writes. |
| **Then: journal and integration design review** | Show planned durable state/migration if needed, rollback/recovery and Connect/Refresh/conflict screens. Obtain review before live storage/permission changes. |
| **Then: disposable linked-vault pilot** | Prove app→file→external editor→app, offline edits, conflict resolution, crashes between each commit, provider races, interrupted writes, revoked/stale access, placeholder/missing-root cases and unchanged historical backups. Real screenshots for each shipped UI step. |
| **Release gate: actual Mac Obsidian + iPhone** | Verify selected iCloud route, repeated foreground/relaunch delivery, title/body/Areas/pins, moves, unfamiliar Markdown and protected audio/transcript references. Record actual versions. Simulator fixtures cannot pass this gate. |

## What was checked for this proposal

Read current instructions/roadmap, PRD §4.6/4.6.1, approved portable contract, Note model, repository revision handling and snapshot Markdown renderer. Checked current official Apple directory guidance and Obsidian Properties/sync guidance on 23 November. No executable tests or new Simulator session were needed for documentation-only work. Live interoperability remains unimplemented; these are acceptance cases, not passing results. The dedicated Obsidian iCloud folder route is the proposed compatibility target, subject to on-device verification; no account setting changes were made.

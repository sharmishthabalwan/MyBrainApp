# Automatic latest-edit policy

23 November 2026 · Owner decision: “Latest version no matter where it was edited should be kept, dont need a conflict resolution experience for this.” This supersedes manual conflict-choice proposals in earlier vault documents.

## Product behaviour

- Automatically make the latest edited whole-note version current, whether it came from Jot or Obsidian. Apply title, body, Areas and pin together; no field merge or preference for one editor.
- No conflict inbox, comparison screen, Use Jot/Use Obsidian, Keep both or decision prompt. An internal conflict signal triggers automatic selection/replanning, not a user task.
- Save the replaced version privately before replacement. Recovery history is separate from the everyday sync flow and is not an extra note. No new deletion/purge policy is selected.
- Local capture/editing remains available when the folder is unavailable. Unsupported metadata, wrong identities, corrupt input or missing files are validation/access errors, not competing edits to choose between. Preserve notes and show retry/status where needed.

## Ordering contract for implementation

Record a durable version token: source edit time in UTC, time provenance/confidence and a stable full-state hash. Include title/body/Areas/pin and relevant protected-state changes; the existing text revision/updatedAt alone does not capture all metadata edits.

For a new Jot change, record its edit time at local commit. For new external bytes, use the file’s valid content-modification timestamp observed with those bytes. Recognise a previously exported/imported version by its stored hash/token and carry its original edit time through retries, copies and acknowledgements. Import/export must not mint a new user-edit time. Unchanged bytes with a changed filesystem timestamp alone do not become a new edit. Unknown-property changes must remain preserved in the candidate document.

Compare known source edit times; later wins. When timestamps are equal, choose the lexicographically greater stable version hash (fixed canonical encoding), independent of editor/location. For missing or unusable timestamps, persist first-observed time as a labelled fallback once; never regenerate it on retries. Persist the chosen order with the operation so restart/replay selects the same winner. These are ordering rules for the initial single Jot reconciler, not proof of a distributed clock protocol.

An editor/provider can change timestamps, and offline clocks can disagree. **Absolute real-world edit order cannot be guaranteed from ordinary Markdown/file timestamps.** The rule is best-effort newest-by-recorded-edit-time, with deterministic fallback and private recovery copies. Do not describe arrival order or a sync-created modification time as proven original edit order. Actual Obsidian/iCloud timestamp behaviour needs measurement before live acceptance.

Re-read both sides before applying. If either changed after selection, preserve the new input and reselect using the same rule; do not apply a stale winner. A complete recovery intent and losing bytes must be durable before any replacement. Storage failure pauses replacement without losing either input.

Implementation update: the [isolated journal/selector](RECOVERY_JOURNAL_REVIEW.md) now passes its recovery checks. The policy below remains the integration contract; app/provider wiring is still pending.

## Tests and current boundary

Add cases where each editor is newer; title/Area/pin-only edits; offline delayed delivery; equal/missing timestamps; skewed clocks; repeated exports/imports with no user change; provider-generated mtime changes; a newer edit arriving during application; durable losing-version retention and restart-stable selection. Passing isolated ordering/recovery cases are recorded in the linked implementation verification; real provider/clock behaviour remains untested.

The earlier 42-check pure planner still returns an internal `conflict` diagnostic; the new recovery selector handles supplied versions separately. Its results remain valid for the old bounded foundation; the selector is implemented in isolation, not connected to live notes. The next isolated journal build must include the ordering/retention cases above. Live-library access, bookmarks, migration, media and integration remain separately gated. First disposable linked pilot remains text-only; this does not remove full first-release interoperability requirements.

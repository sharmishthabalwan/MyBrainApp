# Vault recovery, permissions and integration design

23 November 2026 · Design checkpoint following acceptance of the [42-check foundation](VAULT_FOUNDATION_REVIEW.md). Read the [short screen review](VAULT_RECOVERY_REVIEW.md) first. This proposes storage/recovery behaviour; it does not activate it.

The owner subsequently selected [automatic latest-edit wins](LATEST_EDIT_POLICY.md), with no conflict-resolution experience. This supersedes manual-choice wording in older designs. Internal divergent-state records remain useful for automatic selection and private recovery.

## Storage recommendation

Keep the active V6 store unchanged. Add a versioned **private file-backed journal** under `Application Support/MyBrain/VaultJournal/<library UUID>/<vault UUID>/`. It contains a connection generation, base snapshots, pending operations, retained conflict variants and immutable checksum-addressed payloads. Bookmarks belong only to the device’s private connection record, not portable files or Git. There is one writer for a library/vault pair.

Use `jot.journal.v1`, separate from `jot.vault.v1`, `jot.snapshot.v1` and the Core Data model version. A committed manifest references only complete validated payloads. Stage and flush payloads first, then atomically publish/flush the manifest; immutable previous manifests/payloads remain available. On open, a malformed committed manifest or hash mismatch stops reconciliation visibly; never silently roll back to an older base or reset. Temporary/uncommitted files are not acknowledged operations. Resource exhaustion pauses reconciliation without blocking ordinary note saving. No automatic retention/purge policy is authorised; impose a tested pilot byte limit and surface a recoverable storage error.

The journal and Core Data are **not one transaction**. Safety comes from durable intent plus conditional, idempotent application and observed-state recovery. Full local-state fingerprints include title/body, pin, Area IDs and protected asset/transcript state; text revision alone is insufficient. Persist exact raw external bytes, original/source metadata and base/catalogue context. Payloads are data, never executable instructions. Revalidate journal paths, format, sizes and hashes on every open.

## Operation record and transitions

An operation records library/vault/connection generation, stable operation and note IDs, planner proposal ID, action, base/raw documents and catalogue, old/target complete local state, expected file hash/path, proposed file bytes, original provenance/protected references, stage and error. Keep original inputs even after automatic selection. Record source edit times/provenance and the selected stable ordering token. Restart correctness depends on observed fingerprints and bytes, not a stage flag alone.

| Stage | Durable prerequisite and recovery |
| --- | --- |
| **Prepared** | Complete input/target payloads and intent are committed before any side effect. On restart, observe both sides again. |
| **Local applied** | For an incoming edit, apply supported title/body/Areas/pin in one existing-store writer transaction only if the entire old fingerprint still matches. If the exact target is already present, acknowledge that side without applying twice. Otherwise reobserve and automatically reselect; never apply a stale winner. |
| **File applied** | Re-read/co-ordinate the intended path; publish proposed bytes only if the observed input still matches, or recognise already-present target bytes. Create refuses an existing destination. Preserve the previous bytes before replacement. Changed/moved input is reobserved/replanned; unavailable input waits for retry. |
| **Acknowledged** | Verify the intended complete local state and file bytes, then advance the base and mark completion in one journal-manifest commit. Later changes are a new operation; this is not proof of remote upload. |
| **Divergence/error** | Retain all observed alternatives. Valid competing edits enter automatic newest-version selection; changed input triggers reselection. Corrupt/unavailable input pauses that item for retry. There is no conflict-choice UI. Advance the base only after successful verified application; never infer deletion. |

Jot-only saves are already committed locally before file work. A crash between ordinary note save and journal preparation is found by comparing the database with durable bases on the next scan. External-only edits are journaled before database writes. A crash after a side effect but before stage recording is recovered by comparing observed old/target fingerprints; any other state blocks/replans. For an external note create, allocate its new ID once in durable intent before database insertion or ID stamping. Idempotent retries use that ID; they never create a second note.

Current `NoteRepository.save` and Area/pin actions do not provide this complete-state conditional transaction as one reconciliation API. A later adapter must add it using the existing private writer/context, with rollback and full fingerprint checks. This is a reviewed behaviour change, not permission to call today’s independent save methods in sequence. No adapter or production model is changed in the next isolated-journal build.

File coordination protects cooperating local access; it is not a distributed transaction with Obsidian/iCloud. Preserve input bytes, recheck before/after writes, detect provider conflict versions and replan on later delivery. Do not claim all cross-device races can be prevented by a hash check. The journal-only build can prove process-restart/replay behaviour; real provider races and sudden power-loss durability need separate evidence.

## Connect, refresh and disconnect

- Reuse the existing drive entry point; proposed modal becomes Files & backups, with separate Obsidian and backup sections. No burger menu/new home CTA. Native folder picker → read-only suitability preview → explicit Connect confirmation. First pilot selects an empty dedicated folder; no automatic existing-vault adoption. Cancel publishes no notes and retains no bookmark.
- On confirmation, create durable connection intent and a versioned root marker binding vault/library IDs. Retain device-local bookmark using Apple’s supported directory access flow. Failure cannot leave an apparently connected folder: show pending setup and retry/reselect. Partial initial publication is journaled per note; resume rather than initialise again. Reject snapshot roots and overlapping known backup/live roots before writes. Root-marker mismatch or unfamiliar non-empty content requires review.
- Each operation resolves/checks the bookmark, balances scoped access and uses coordinated I/O. Permission loss, stale bookmark, inaccessible/empty root or undownloaded files pause work without deletion. Reselect must match root IDs; a different root requires a new reviewed connection/bootstrap, not transfer of the old base.
- Refresh/open/foreground serialize scans and recovery before new plans. Do not reconcile a note with an active unsaved editor draft; defer it or preserve the draft for review. Multiple taps coalesce. On background/cancel, stop scheduling new actions; keep committed intents for replay. No promised background interval.
- Disconnect stops scheduling, allows an in-flight atomic step to finish, durably disables the connection generation and releases/deletes its local bookmark. Keep current notes, external files, pending intent and conflicts. An old callback cannot apply under a newer/disconnected generation. Reconnect the same identity deliberately and revalidate everything; a replaced generation cannot inherit acknowledgements blindly.
- Status distinguishes not connected, setup pending, checking, pending changes, folder unavailable and last successful check. Show partial failures/counts; successful items do not hide blocked ones. Never display “iCloud synced” based only on a local write.

Apple documents [directory bookmarks/scoped access](https://developer.apple.com/documentation/uikit/providing-access-to-directories) and [coordination among participating processes](https://developer.apple.com/documentation/foundation/nsfilecoordinator). These API contracts were checked on 23 November; the proposed integration remains untested.

## Automatic selection and media boundary

Use the [latest-edit policy](LATEST_EDIT_POLICY.md) for the complete supported note state. There is no conflict inbox or comparison/Keep-both UI. Retain losing source bytes privately before replacement. If a fresh observation changes the candidates, reselect automatically; validation errors remain separate. Recovery history must survive restart and eventually clean backup/restore. No automatic field merge or new visible duplicate note is created.

First connected pilot is text-only. Audio-bearing notes and changed protected references are reported as outside pilot scope, not rewritten or marked reconciled. The journal must still preserve opaque protected-state tokens. Copying audio/transcript ownership safely and exposing read-only sidecars require a separate reviewed media increment before full release acceptance. No photo/video import, source rewriting, deletion propagation, conflict pruning or AI write-back is authorised. Missing files remain review items; historical backups are never overwritten. CloudKit cannot become a second independent writer.

Current saved-notes backups do not include this proposed private journal or private superseded-version history. Before connecting a real library, separately review and test a versioned backup/restore extension that preserves retained variants and their identities. Do not silently change the existing snapshot-v1 format. The isolated journal build leaves current backups unchanged.

Existing codec limits remain. Unknown YAML is opaque, not fully validated; before live acceptance, check real Obsidian output and enforce a safe supported contract. Unsupported notes must remain untouched with a visible exception.

## Approved-next-build proposal and test gates

Only the following isolated recovery foundation is requested for approval now. It adds no production link/bookmark/schema or app screens.

| Checkpoint | Acceptance cases and dependencies |
| --- | --- |
| **Private journal + fake-store runner** | Reopen after preparation and every side-effect/acknowledgement boundary; retry already-applied exact targets once; retain every observed input and reselect when newer local/external edits arrive; conditional rollback; stable create IDs; newest-edit selection in both directions, equal/missing timestamps, clock skew, sync timestamp loops, repeated and changed variants; corrupt/truncated/missing manifest/payload, symlink/path escape, wrong identity/format, disk-write failure and quota. Previously committed input survives failed publication. Disconnect/generation change blocks stale callbacks. Fake store must model one atomic conditional transaction; does not prove Core Data. Use synthetic temp directories and iOS source type-check. |
| **Subsequent disposable UI/integration pilot** | Review/implement the real repository adapter and permission controls within an isolated bundle/library. Test Connect preview/cancel/restart/partial setup, root/backup separation, bookmarks/revocation/reselect, scans/drafts, note↔file round-trip, replay after process termination and automatic newest-version selection and losing-version retention. Capture real Simulator screenshots and large-text/accessibility evidence. Stop before the owner’s actual library. |
| **Release acceptance** | Actual Mac Obsidian + iPhone/iCloud/provider tests, protected media contract, independent clean restore and original pending phone acceptance. Do not declare SYNC-09 complete from fake-store or Simulator results. |

## Verification of this design checkpoint

Reviewed canonical instructions, roadmap, PRD §4.6.1, accepted isolated foundation/limitations, the pure planner, existing note/Area writer boundaries, backup UI and local backup publication approach. Checked official Apple references, document links and Git diff whitespace. No new executable test, Simulator journey, app/storage/permission change, dependency installation, commit or push occurred. Prior 42 checks remain prior evidence. Stop for owner review of the private journal/fake-store scope above.

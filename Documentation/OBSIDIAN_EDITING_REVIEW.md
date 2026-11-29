# Two-way Obsidian editing · review

**23 November policy update:** [Latest edited version wins automatically](LATEST_EDIT_POLICY.md), with private recovery copies and no conflict-resolution UI. This supersedes earlier manual conflict-choice proposals below; existing implementation/test evidence remains historical.

23 November 2026 · Subsequent approval implemented the [isolated foundation](VAULT_FOUNDATION_REVIEW.md). The design below remains the intended live behaviour.

Original design checkpoint. The backup controls were accepted; no new app behaviour is implemented here.

Keep Jot’s local library and connect a **separate live Markdown vault**. On your Mac, open that folder in Obsidian. Existing dated backups remain independent.

| Your action | Proposed result |
| --- | --- |
| Edit a note in Jot | Save locally immediately; update its live Markdown file when folder access is available. |
| Edit in Obsidian | Jot picks it up on opening, returning to the foreground or tapping Refresh, after the files arrive. |
| Categorise or pin on Mac | Edit the `areas` list or `pinned` checkbox in Obsidian’s Properties. |
| Edit the same note on both devices | Keep both versions and show a comparison; no automatic winner. |
| Rename or move a file | Keep the same note identity. |
| Delete a file or lose folder access | Keep Jot’s note; request review rather than erase it. |

Obsidian supports list and checkbox [Properties](https://obsidian.md/help/properties). The intended Mac/phone folder route is iCloud Drive; actual cross-device compatibility must pass a later device check. No paid Obsidian Sync or plugin is planned. [Obsidian’s sync guidance](https://obsidian.md/help/sync-notes).

**Recommended next build:** an isolated Markdown reader/writer and conflict planner, tested with disposable files. Prove text, optional titles, Areas, pins, renames, unknown properties and conflicting edits before connecting your real library or retaining folder permissions. No database migration is needed for that test-only foundation.

Then review the Connect vault / Refresh / conflict-preview screens and durable recovery journal before integration. Saved audio/transcript references remain protected; adding new photos, videos or audio from Mac is a separate media checkpoint.

**Review decision:** approve the isolated foundation above. This does not authorise live-library reconciliation or a permission/storage migration. [Technical contract and acceptance checks](OBSIDIAN_RECONCILIATION_DESIGN.md).

No new UI exists to screenshot yet. The table describes intended behaviour; it is not test evidence. Two-way editing remains required for the first usable release.

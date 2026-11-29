# Vault recovery and connection · review

Implementation update: the [private recovery foundation](RECOVERY_JOURNAL_REVIEW.md) is now implemented in isolation. Screens and folder access remain proposed.

23 November 2026 · Proposed screens and behaviour, **not working app screenshots**.

**Latest version wins automatically**, whether edited in Jot or Obsidian. There is no conflict-resolution screen. [Ordering and recovery policy](LATEST_EDIT_POLICY.md).

Jot keeps a private recovery log before applying changes. If the app closes midway, it checks what actually saved before continuing. Your current database needs no migration for the proposed recovery foundation.

```text
Files & backups
──────────────────────────────
OBSIDIAN
Not connected
[ Connect a folder ]

BACKUPS
[ Export backup ]
[ Restore backup ]
```

The existing drive icon opens this panel. Choose a new empty folder, review the destination and note count, then confirm. Backup folders cannot be reused as live vaults.

```text
Obsidian folder             [×]
──────────────────────────────
Jot Live · folder available
Last checked: Today, 12:30
2 changes waiting
Latest edits applied automatically

[ Refresh ]
[ Disconnect folder ]
```

“Checked” means Jot read the available files; it does not claim iCloud finished uploading. Folder access problems pause reconciliation while local notes remain editable.

If both sides changed, Jot selects the newer recorded edit and privately retains the replaced version. Equal or uncertain times use a consistent fallback. Offline clock differences mean perfect real-world ordering cannot be promised from file timestamps alone.

**Next build for approval:** the private recovery log, automatic newest-version selector and restart/failure tests, using disposable files and a fake note store. No live library, saved folder permission or database migration. Screen implementation follows with real Simulator screenshots.

The first connected pilot will use disposable text notes; recordings stay untouched. Full two-way Obsidian editing remains a first-usable-release requirement.

[Recovery rules, permissions and test cases](VAULT_RECOVERY_DESIGN.md).

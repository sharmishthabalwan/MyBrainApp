# Obsidian editing foundation · review

23 November 2026 · The isolated foundation is implemented. Nothing is connected to your real notes yet.

| Check | Result |
| --- | --- |
| Text, optional titles, Areas and pins | Read/write checks passed. |
| Markdown, unfamiliar properties and comments | Preserved in the tested examples. |
| Renamed/moved files | Keep their permanent note ID. |
| Duplicate IDs, unsafe paths or unavailable files | Blocked for review. |
| Both sides edit the same note | A conflict is proposed; all three inputs are retained in memory. |

**42 automated checks passed**, plus an iOS 18 minimum-target type-check. These are isolated code checks, not a working Obsidian sync or phone test.

[See actual generated conflict output](Examples/VaultFoundation/README.md): Jot says “Saturday”, Obsidian says “Sunday”; the checker chooses **conflict**, with no automatic winner. [Base](Examples/VaultFoundation/Base.md) · [Jot version](Examples/VaultFoundation/Jot.md) · [Obsidian version](Examples/VaultFoundation/Obsidian.md).

No app screens changed, so there are no new Simulator screenshots or phone steps to test. Your library, backups and folder permissions are untouched. No commit or push.

**Next checkpoint:** design durable recovery across app restarts and the Connect vault / Refresh / conflict-review screens, before connecting a disposable library. Two-way Obsidian editing remains required for the first usable release.

[Engineering checks and limits](VAULT_FOUNDATION_VERIFICATION.md).

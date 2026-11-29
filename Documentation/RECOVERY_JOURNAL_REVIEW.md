# Latest-edit recovery · review

23 November 2026 · Isolated implementation ready. No new app screens or live-library connection yet.

| Tested situation | Result |
| --- | --- |
| Jot’s edit is newer | Jot’s version wins automatically. |
| Obsidian’s edit is newer | Obsidian’s version wins automatically. |
| Same timestamp | A stable tie rule selects the same result on retry. |
| App closes halfway through saving | Reopening resumes without applying the update twice. |
| A newer edit arrives during a save | Preserve it and reselect automatically. |
| Replaced version | Retained privately; no conflict screen or extra note. |

**51 recovery checks passed**, including 12 abrupt subprocess-exit/reopen cases. The earlier **42 foundation checks** also pass. Recovery sources passed an iOS 18 minimum-target type-check. These are isolated code checks, not working Obsidian/iCloud sync or real-phone acceptance.

The recovery log preserves committed input when a later write fails. A corrupt log stops reconciliation rather than resetting it. Local note saving remains an independent integration requirement.

No app, permission, database model, account, commit or push changed. There are no new Simulator screens to test at this checkpoint.

**Next proposed checkpoint:** connect a disposable text-only library and native folder/status controls, using one conditional note/metadata transaction. Review actual Simulator screenshots before connecting your real notes. The parallel photo/video implementation remains on its separate branch.

[Technical evidence and limitations](RECOVERY_JOURNAL_VERIFICATION.md).

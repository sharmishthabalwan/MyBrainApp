# Local backup and fresh restore · review

23 November 2026 · Implemented foundation; no new app buttons yet.

```mermaid
flowchart LR
    A[Synthetic library] --> B[Markdown + metadata + original audio]
    B --> C[Remove original test library]
    C --> D[Restore a fresh library]
    D --> E[Reopen and compare everything]
```

**Passed:** 69 unit/integration tests, including 12 new backup scenarios, plus the Release Simulator build.

| Review | Evidence |
| --- | --- |
| What gets exported? | [Actual generated folder](Examples/LocalBackupV1/README.md), with two notes, Areas/pin properties, audio and two synthetic transcripts. |
| Does restore depend on the old library? | The integration test removes the source library, restores and reopens twice; saved values and audio bytes match. |
| What if something goes wrong? | Missing/corrupt/incomplete data, unsafe paths, duplicate IDs and stale metadata are refused. Injected commit/publication failures leave no published partial library and can retry. Existing destinations are never replaced. |
| What about unfinished transcription? | Restores as interrupted/retryable, preserving any earlier saved text and original audio. |

**Ready:** the local export/restore engine and real generated review files. No database migration, AI connection or changes to the owner's library were made. There are no new UI steps or screenshots in this foundation checkpoint.

**Next proposed checkpoint:** add the user-facing export/restore review controls and selected-folder delivery. Folder permissions, iCloud scheduling and two-way Obsidian reconciliation still need their own reviewed increments. The first usable release's two-way editing requirement remains in scope.

[Engineering verification and limits](LOCAL_BACKUP_VERIFICATION.md). Changes remain local and uncommitted.

# Latest-edit journal · verification

23 November 2026 · Owner authorised “Lets continue with the implementation” after selecting automatic newest-edit wins. This implements the isolated journal/fake-store checkpoint only.

## Implementation

`App/Interoperability/VaultRecovery.swift` adds complete editable-state/document edit tokens, persisted source-time or first-observed fallback, deterministic ordering, known-content token reuse, durable import-ID reservation and conditional recovery. The latest retained supported version is considered even after delayed older bytes reappear. Explicit user-edit events can represent a revert to previously seen content. The caller must distinguish those events from sync materialisation. Competing edits do not produce a user-facing conflict task.

`App/Interoperability/VaultJournal.swift` persists `jot.journal.v1` in a caller-supplied private directory. It uses an exclusive writer lock, immutable checksum-protected manifest generations, flushed payload/head writes and atomic head publication. Previous generations/variants are retained with no automatic pruning. Default cumulative quota is 128 MiB; individual manifest limit is 16 MiB, with 4,096 versions/operations/reservations. Capacity/write failures prevent replacement rather than deleting retained input. Missing/corrupt committed data never triggers silent reset or fallback to an older acknowledged base.

Recovery compares actual complete input/target fingerprints. Side effects require conditional compare-and-save; bases advance only after both sides verify. A disconnect changes the generation and prevents later callbacks from continuing. Superseded operations have durable replacement links; stable attempt IDs prevent replay cycles when older input combinations reappear. Unavailable/missing replicas never imply deletion. New-note insertion requires explicit create authorisation and a durably reserved ID.

The journal stores raw note documents, title/body/Area IDs/pin, source Area-name mapping, times and opaque protected-state tokens. It validates the names/IDs against the document. It does not copy audio or validate real asset bytes; changed protected references are blocked. Immutable original-capture metadata must remain protected by a future production adapter. No app model migration is needed or activated.

## Reproduction and passing evidence

```sh
python3 Tests/Support/run_vault_recovery_checks.py --ios-typecheck
python3 Tests/Support/run_vault_foundation_checks.py
```

- **51 recovery checks, zero failures:** `/private/tmp/JotRecoveryComplete.log`. Swift 6 warnings treated as errors; iOS 18 Simulator-target source type-check passes.
- **42 prior foundation checks, zero failures:** `/private/tmp/JotRecoveryFoundationRegression.log`.
- Test runner: `Tests/Interoperability/VaultRecoveryChecks.swift`; build script: `Tests/Support/run_vault_recovery_checks.py`. Fake replicas persist synthetic JSON and model one atomic conditional save.
- Twelve subprocess cases abruptly `_exit` after preparation, local side effect, local stage commit, external side effect, external stage commit or acknowledgement, with each replica winning in turn. A fresh process/object reopens the journal, preserves the losing input and applies the changed replica exactly once.
- Further cases cover source/tie/fallback clocks, offline delayed delivery, known-byte mtime changes, explicit reverts, pin/Area-only updates, mid-operation/CAS races, restart between replacement commits, reappearing old inputs, stale acknowledgements, unavailable replicas, atomic fake-store failure, stable creates/reservations, disconnect/generation gates, single-writer lock, corrupt/truncated/missing/wrong-format journals, wrong identities, symlink/path escape, quota and injected failure before head publication.
- Tests found and fixed restart gaps in superseded-operation redirection and replay cycles, made token reuse deterministic when time provenance differs, and prevented a prepared target from acknowledging over a newer already-retained version.

The executable checks run on macOS with local disposable files. iOS verification is source type-check only. No new full app build, Simulator UI journey, Core Data integration, actual Obsidian, file-provider/iCloud, microphone or phone test was performed. Earlier app test results remain historical. These checks prove neither sudden power-loss durability nor distributed atomicity.

## Remaining integration gates

The journal/recovery sources remain unlinked from `MyBrainApp.xcodeproj`; the existing pure three-way planner still has an internal conflict diagnostic. The new selector works on validated supplied versions in the isolated recovery runner; no live scan pipeline invokes it yet.

Before a disposable linked pilot, implement one real full-state conditional repository transaction, trustworthy coordinated provider observations, root/identity/catalogue/protected-reference validation, note/path mapping, source edit-time capture including pin/Areas and import-time preservation, generation-safe bookmark management and native status controls. The current fake replica does not establish those behaviours. Actual external reverts/mtime quirks and offline clock differences need measurement; newest-by-recorded-time cannot prove absolute real-world chronology.

Unknown YAML remains opaque under the earlier codec’s bounded contract; actual Obsidian compatibility is still a gate. Historical snapshot-v1 backups do not contain this journal. Before real-library use, review/test a versioned export/restore route for retained variants without silently changing current backups. Audio/media sync, CloudKit, AI/MCP and device acceptance remain separate.

No dependencies, account/portal/signing changes, commits, pushes or merges. The source checkout’s concurrent work was preserved. Photo/video and phone-shortcut plans and the car prototype are isolated in their own branches; none were merged here. Stop for owner review of this recovery increment.

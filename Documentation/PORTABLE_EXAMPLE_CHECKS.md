# Portable example · checks

23 November 2026 · Fixture consistency checks only; no app exporter/importer exists.

| Check performed | Result |
| --- | --- |
| Two Markdown notes: IDs, title/empty title, Area names, pin values and exact body match restore metadata | Passed |
| Note file SHA-256 and canonical JSON state fingerprints | Passed |
| UTF-8/Unicode metadata JSON serialization round-trip | Passed |
| One relative audio link resolves inside example folder | Passed |
| Original synthetic asset byte count, SHA-256 and MPEG-4 header | Passed |
| Changing only pin or only Areas changes fingerprint, for both notes (four cases) | Passed |
| Mock AI suggestion matches library/snapshot/note/base fingerprint and valid Area ID; auto-apply false | Passed |
| Installed macOS `afinfo` inspects generated media | Mono AAC, 16 kHz, 0.5 seconds |
| Git diff whitespace check | Passed |

The tone was generated from synthetic samples using macOS `afconvert`; no microphone, personal recordings, app database or external AI service was used. No dependencies were installed. JSON files are example data; documentation is Markdown.

Not performed: Obsidian UI opening/editing, YAML parser round-trip, actual playback, Jot export or clean restore, conflict/deletion/retry handling, iCloud delivery, automatic scheduling, AI inference/write-back, photos/videos or transcript recovery. The pin/Area checks demonstrate the proposed fingerprint's sensitivity, not an implemented stale-result guard. Native app code, database model and library were unchanged.

Review: [short proposal](PORTABLE_STORAGE_REVIEW.md), [engineering draft](PORTABLE_STORAGE_CONTRACT_DRAFT.md), [example folder](Examples/PortableDraft/README.md).

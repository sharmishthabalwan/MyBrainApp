# Backup controls and folder delivery · checkpoint

23 November 2026 · Owner authorised “Looks good. Move to next” after the local-backup review.

Add a Backups control on All, Export backup and Restore backup actions using the system folder picker, progress/cancel/error states and a durable list of recovered copies. Export creates a new dated folder in the selected destination. Restore copies and validates the selected backup, then creates a new private library; a read-only preview lets the owner review notes, Areas, pins, audio and transcripts. The active library is never replaced or merged in this checkpoint.

Folder access is one operation at a time using security-scoped URLs and NSFileCoordinator; no persistent bookmarks, schedules, provider/account settings or new iCloud entitlement. Enable Documents visibility/open-in-place so the app's Backups folder can be selected in Files; the existing database remains in Application Support. Persist the source library ID and last successful export status. Recovered copies survive relaunch.

Checks: selected-folder copy integrity and non-overwrite, unavailable/corrupt input, cancelled picker, stable identity and history on reopen, restored read-only preview with original library intact, Simulator UI screenshots and a release build. Use synthetic notes and On My iPhone only; no real iCloud upload or device acceptance claim.

Deferred: active-library switching/merge/deletion, automatic iCloud export, live Obsidian reconciliation, AI/MCP access and media expansion. Two-way Obsidian editing remains required for the first usable release unless a Mac alternative is accepted.

API references checked: [directory picker and scoped access](https://developer.apple.com/documentation/uikit/providing-access-to-directories), [file coordination](https://developer.apple.com/documentation/foundation/nsfilecoordinator).

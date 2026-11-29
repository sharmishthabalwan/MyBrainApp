# Portable storage · review before implementation

**23 November policy update:** [Latest edited version wins automatically](LATEST_EDIT_POLICY.md), with private recovery copies and no conflict-resolution UI. This supersedes earlier manual conflict-choice proposals below; existing implementation/test evidence remains historical.

23 November 2026 · Proposal and synthetic files only. No library migration or application changes.

**Recommendation:** retain Jot's reliable local database for now. Add a portable folder contract, then a reconciler for external edits. Replacing the database with files immediately would add risk to capture, search and audio recovery. This is a proposal for approval, not a storage decision already implemented. CloudKit needs a later compatibility prototype; do not run independent CloudKit and file sync writers against the same notes without one reviewed conflict policy.

```mermaid
flowchart LR
    J[Jot local library] <-->|Reconcile edits| V[Live Markdown vault]
    V <-->|Edit on Mac| O[Obsidian]
    J -->|New dated copy| B[Versioned backups]
    B -->|Selected folder| A[External AI tool]
    A --> S[Separate reflections and suggestions]
    S -->|Review and accept| J
```

The arrows describe intended behaviour, not working integrations.

## What you would see

[Open the synthetic example](Examples/PortableDraft/README.md): two readable Markdown notes, Work/pin properties, a tiny generated audio file, and separate mock AI output.

| Place | Purpose | What happens when edited |
| --- | --- | --- |
| **Live vault** | Everyday Obsidian reading/editing | Jot reconciles title, body, Areas and pins on foreground/manual Refresh after files arrive. Retain both versions when changes conflict. |
| **Dated backups** | Recovery and portability | Each successful backup is a new complete snapshot; never refresh it in place or silently prune it. Editing a copy does not edit Jot. |
| **AI output folder** | Reflections and suggested Areas | Import preview, then accept/reject. Original notes and manual metadata remain intact. |

Backups and the live vault use separate selected roots; neither may sit inside the other. AI input is a selected completed snapshot or a consistent read-only selection from the live vault. Its output stays separate from immutable backups. Manual Export/Refresh must work; automatic scheduling and iCloud delivery are best effort.

In Obsidian, `areas` is a list and `pinned` a checkbox, rather than Jot's bubble and icon controls. These properties are not Obsidian's tab pinning. [Obsidian properties](https://obsidian.md/help/properties) and [media formats](https://obsidian.md/help/file-formats) support this proposed presentation; app interoperability remains untested.

**Suggested first build:** local export and clean restore using disposable notes; add folder delivery, two-way editing and AI integration as later reviewable checkpoints. Photos/video support and custom MCP remain separate increments.

**Your review decision:** approve the database-plus-reconciled-folder direction and these boundaries before implementation. Two-way Obsidian stays a first-usable-release requirement; the unverified Mac alternative has not replaced it. Priority/urgency remain deferred.

Verification for this proposal is in [example checks](PORTABLE_EXAMPLE_CHECKS.md). No app UI changed, so no new Simulator screenshots were taken. The files above are the review artifact.

[Engineering details and acceptance cases](PORTABLE_STORAGE_CONTRACT_DRAFT.md) are available for later implementation.

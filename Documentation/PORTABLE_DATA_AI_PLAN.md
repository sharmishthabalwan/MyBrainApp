# Portable notes and external AI · agreed direction

19 November 2026 · Architecture compatibility confirmed by requirements/source review; integrations remain unbuilt and untested.

The owner agreed to proceed provided Jot preserves portable iCloud/Markdown exports and a route for periodic external AI reflection and categorisation. This approval covers the bounded Mac feasibility check and planning these contracts. It does not approve a complete Mac build, storage migration, external account connection, installation, paid service or sending private notes to AI.

## What should remain possible

- Export an Obsidian-ready folder: one Markdown file per note, documented metadata, relative attachment links and original attachment files. Include enough structured metadata to restore Areas, pin state, timestamps and stable note identity. Final file layout/schema needs review.
- Offer manual Export/Back up now and best-effort periodic export to an authorised iCloud Drive folder. Keep immutable dated backups separate from any refreshed working folder, so refreshing an export cannot erase external edits or backup history.
- Let a user-selected AI tool read an explicitly selected exported folder. Tool compatibility must be tested; not every web chat can access local folders. Transcripts are useful text inputs; understanding audio/images/video depends on the chosen model and is separate from exporting their original bytes.
- Later, provide an opt-in MCP adapter over the same note IDs and portable data contract. MCP is a connector, not an AI engine or scheduler. No custom server is needed for the first folder-based route.
- Run reflections/categories as optional jobs independent of core capture. Store reflections separately and category suggestions with source note IDs/revisions, model/provider and processing date. Import/apply through a reviewed path that rejects stale results, preserves original text and respects manual corrections. Export alone cannot apply changes back to the app.

This complements the roadmap's AI-01–10 and later EXT-01; it does not enable priority/urgency again. Two-way Obsidian SYNC-09 remains required unless the owner accepts a demonstrated Mac alternative. Periodic snapshots do not satisfy two-way editing.

## Small review checkpoints

1. **Mac feasibility:** maximum one-hour investigation using an isolated copy and disposable data. Try reusing the mobile app; show edit/Areas/pin only if actually runnable. Report build/signing/API blockers and remaining media/sync work. No production storage changes.
2. **Portable contract review:** show a synthetic note, metadata and attachment folder; define snapshot versus live-folder rules and conflict handling. Review before implementation/migration.
3. **Export + clean restore:** verify exact text, IDs, Areas, pins, transcripts and audio checksums in a clean library, failure recovery and repeated exports. Extend asset coverage when photos/videos are implemented.
4. **AI folder round-trip:** with a separately approved tool, read selected synthetic notes, generate a reflection/category proposal, preview and import it safely; test manual overrides, stale results and failures. MCP follows only if needed, under separate review.

The scheduler for periodic AI runs must be selected separately (for example, a Mac-side runner while the Mac is available). Exact unattended iPhone timing is not promised. No AI accuracy, always-on processing or interoperability result is established by this plan.

References: [Apple background scheduling](https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app), [MCP resources](https://github.com/modelcontextprotocol/modelcontextprotocol/blob/main/docs/specification/2025-11-25/server/resources.mdx), [PRD](../personal_knowledge_app_requirements_and_roadmap.md#44-ai-enrichment--p0).

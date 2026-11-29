# Open the Snapshot example in Obsidian

Synthetic review data only. No Jot exporter, importer or AI model produced these files. The audio is a generated half-second tone, not a recording of a person.

Open the **Snapshot** subfolder as a vault, then open **Notes/Weekend walk--11111111.md**. It has an optional title, Work Area, pinned checkbox and relative audio link. The other note has no title or assigned Area. Obsidian may rewrite the JSON frontmatter as YAML; both are supported by Obsidian, but a Jot reader has not been implemented or tested.

- `Snapshot/Notes/`: ordinary Markdown with human-editable Areas and pin properties.
- `Snapshot/Attachments/`: standalone original-media example.
- `Snapshot/manifest.json`: proposed restore metadata, original captured text and integrity hashes. It is data, not project documentation. Do not edit it for everyday note changes.
- `AI-Proposals/`: a manually authored suggestion/reflection outside the snapshot, demonstrating separate outputs. Nothing is automatically applied. A real AI run must write to a separate output folder, never into an immutable snapshot.

This is a sample snapshot, not a live sync folder. Editing it changes this example only; changes do not appear in Jot. It is not a backup of the app. No photos/videos or successful transcript are included, so this sample does not validate their export/restore.

Read the [short storage review](../../PORTABLE_STORAGE_REVIEW.md) before approving an implementation. Opening the example in Obsidian is optional and was not performed by the agent.

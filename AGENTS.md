# Canonical project instructions

These are the shared project instructions for Claude, Codex and Cursor. Keep tool-specific entry points as references to this file, not copies of these rules.

The product is **Jot**. The Xcode project and GitHub repository are still named MyBrainApp. The project lives at `~/Developer/Jot`; it must not be kept in iCloud Drive or another syncing folder.

## Read before working

1. This file and [Documentation/STATUS.md](Documentation/STATUS.md): what exists, what is isolated, and what is next.
2. The newest entries of [Documentation/DECISIONS.md](Documentation/DECISIONS.md). Older entries are history; read them only when relevant.
3. The parts of `personal_knowledge_app_requirements_and_roadmap.md` (the draft PRD) relevant to your task. It is product intent and a long-term roadmap, not blanket permission to implement it.
4. The existing files and local changes you are about to touch.

The owner's explicit task and approved scope govern execution. Do not silently drop or change PRD priorities. Conflicts between a proposal and product intent need the owner's review.

## Product rules

- Native iPhone app, local-first. Saving notes and audio must work with no network, server or paid account.
- Titles are optional. Untitled notes preview their body. Links are tappable inline.
- Tap saved content to edit; Back saves. The pin is an icon at the top right. Pinned notes sit above regular notes, latest text edit first. Areas are assigned manually and a note can be in several.
- Phone recording: tap to start, no hold or lock. Pause, paused playback, Resume, confirmed Delete, and Save as the primary action. Keep the existing interruption and background protection.
- Original audio must survive failed transcription. Saved originals are never deleted automatically. AI must not silently rewrite original text.
- Ten photos per note and 60-second videos by default, both configurable.
- Two-way Obsidian editing is required for the first usable release. The latest complete edit from either side wins automatically; replaced versions are kept privately. There is no conflict-choice screen.
- The first published version includes the Apple Watch app and the CarPlay app. An Android version is wanted; its timing is undecided.
- Parked: the MyMind redesign, priority/urgency, CloudKit. No AI upload, remote enrichment, transcription service or MCP server is enabled.

## Working agreement

- The owner is a product manager. Do the technical work yourself and explain outcomes, trade-offs and blockers briefly in plain English.
- Work in milestones. Before starting one, state its scope and how it will be verified. At its end, report and stop for review.
- **Git:** `main` is the published baseline. Do each milestone on its own branch and open a pull request. Never push to `main` directly and never merge a pull request without the owner's say-so. Never use `git add .`; stage files deliberately.
- **Parallel work:** one writer per working copy. Separate sessions or agents may run a milestone in their own worktree once the owner has agreed that milestone. Record the outcome in `STATUS.md` so the next session can start cold.
- Ask before: installing tools or dependencies, incurring costs, changing accounts, signing or paid services, changing the data model or adding a migration, changing permissions, or changing deletion and audio-retention behaviour.
- Do not delete or overwrite the owner's existing files without authorisation. Preserve unrelated content when editing.
- Never commit secrets, personal notes, real recordings, exports, signing material or credentials. Use synthetic fixtures. The repository is public.
- Project documentation is Markdown. Keep the PRD at the repository root.
- Keep documentation light: update `STATUS.md`, add a `DECISIONS.md` entry when the owner decides something, and put milestone evidence in the pull request. Do not write a new review document for every checkpoint.

## Engineering principles

- Prefer native Swift and SwiftUI with no third-party packages unless approved. Core Data with SQLite is the store; `NoteRepository` is the only database writer.
- Save locally before any optional work. Capture and search must never depend on a network.
- Keep stable IDs, timestamps, schema versions and persistence boundaries explicit.
- Check current Apple API availability, deployment targets and entitlement rules against official documentation before relying on them. Do not invent API contracts or infer capabilities from device names.
- Run the narrowest meaningful checks. Persistence needs relaunch verification; export needs restore verification; voice needs real-device tests.
- Say exactly what kind of evidence you have: source inspection, successful build, Simulator test, or real-device test. Never claim microphone, offline, CarPlay or Watch behaviour from a fixture or a build. Report failures and untested behaviour honestly.
- Do not uninstall the app or delete its sandbox to refresh a build. UI tests use an isolated store.

## Milestone report

Briefly report what changed, what was tested and the result, blockers, decisions needed, and the next proposed milestone. Then wait for review.

# MyBrainApp

A planned native iPhone app for capturing and finding personal knowledge offline.

**Status: setup only, 1 November 2026.** No application code, Xcode project or tested app features exist yet. Nothing has been committed or pushed.

## Start here

- [Draft PRD](personal_knowledge_app_requirements_and_roadmap.md): long-term product intent; retained unchanged at its original location.
- [Working roadmap](Documentation/ROADMAP.md): proposed one-day scope, review checkpoints, tool checks and blockers.
- [Canonical agent instructions](AGENTS.md): shared working rules for Codex, Claude and Cursor.
- [Claude entry point](CLAUDE.md): references the same instructions.

The immediate proposal is a local text-note app: type/paste, save, browse, edit and search. Voice, sync, AI and companion apps remain in the PRD for later review. This prototype will not satisfy the PRD's full M1 or public-release criteria.

## Local development

Open this folder as the project root in your editor. Codex should follow `AGENTS.md`; Claude should load `CLAUDE.md`, which imports it. In Cursor, use `AGENTS.md` as the project instructions; if it is not loaded automatically in your version, attach it to the chat before work. Keep shared rules in that one Markdown file.

Git and command-line Swift are available. Full Xcode and an iOS Simulator runtime are prerequisites for the next implementation checkpoint and are currently unavailable to this setup. Installation requires owner approval. After installation, verify `xcode-select -p`, `xcodebuild -version` and `xcrun simctl list devices available` before creating the app. Confirm an iPhone simulator boots before claiming simulator usability.

No build or test command exists yet. Once a project exists, document its actual scheme, supported OS, selected simulator and reproducible build/test commands here. A real iPhone run will additionally require device access and signing configuration; neither has been verified.

## Data and repository hygiene

Use synthetic test notes only. Keep private notes, audio, exports, credentials and signing material out of Git. All project documentation must use Markdown (`.md`). No remote or open-source licence has been selected; public sharing is a later decision.

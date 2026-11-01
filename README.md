# MyBrainApp

A planned native iPhone app for capturing and finding personal knowledge offline.

**Status: implementation plan awaiting review, 1 November 2026.** No application code, Xcode project or tested app features exist yet. Initial setup is committed locally as `a2b4706`; nothing has been pushed.

## Start here

- [Draft PRD](personal_knowledge_app_requirements_and_roadmap.md): long-term product intent; retained unchanged at its original location.
- [MVP implementation plan](Documentation/IMPLEMENTATION_PLAN.md): proposed screens, storage, review gates and latest tool checks.
- [Working roadmap](Documentation/ROADMAP.md): proposed one-day scope, review checkpoints, tool checks and blockers.
- [Canonical agent instructions](AGENTS.md): shared working rules for Codex, Claude and Cursor.
- [Claude entry point](CLAUDE.md): references the same instructions.

The immediate proposal is a local text-note app: type/paste, save, browse, edit and search. Voice, sync, AI and companion apps remain in the PRD for later review. This prototype will not satisfy the PRD's full M1 or public-release criteria.

## Local development

Open this folder as the project root in your editor. Codex should follow `AGENTS.md`; Claude should load `CLAUDE.md`, which imports it. In Cursor, use `AGENTS.md` as the project instructions; if it is not loaded automatically in your version, attach it to the chat before work. Keep shared rules in that one Markdown file.

Xcode 27.2, Swift 6.4.2 and Git 2.54.0 are available. The Simulator service responds, but only a Watch runtime is currently installed; the owner is completing iOS downloads. Recheck `xcrun simctl list runtimes` and `xcrun simctl list devices available` after completion, then confirm an iPhone simulator boots before claiming simulator usability. No installation or developer-directory change was performed by the agent.

No build or test command exists yet. Once a project exists, document its actual scheme, supported OS, selected simulator and reproducible build/test commands here. A real iPhone run will additionally require device access and signing configuration; neither has been verified.

## Data and repository hygiene

Use synthetic test notes only. Keep private notes, audio, exports, credentials and signing material out of Git. All project documentation must use Markdown (`.md`). No remote or open-source licence has been selected; public sharing is a later decision.

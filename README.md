# MyBrainApp

Jot is a native iPhone prototype for capturing and finding personal knowledge offline.

GitHub: **[sharmishthabalwan/MyBrainApp](https://github.com/sharmishthabalwan/MyBrainApp)** · public as of the owner’s change on 28 November. [Remote versus local status](Documentation/GITHUB_STATUS.md).

**Start with [current status](Documentation/STATUS.md)** and the [decisions log](Documentation/DECISIONS.md). The links below are the historical review trail up to 28 November 2026; the older [work index](Documentation/WORKSTREAMS.md) is kept for reference. Parallel feature branches are separate previews; they are not all integrated into the original Jot app.

**Status · Isolated latest-edit recovery ready for review, 23 November 2026.** Automatic newest-version selection and a private recovery journal pass 51 recovery checks, 42 foundation regressions and an iOS source type-check. See the [short review](Documentation/RECOVERY_JOURNAL_REVIEW.md). They are not connected to your library yet. Backup controls remain available; live Obsidian/iCloud interoperability and phone acceptance remain pending.

## Start here

- **[Combined voice preview](Documentation/UNIFIED_VOICE_REVIEW.md)**: phone controls + actual Control Centre in one isolated build; seven UI journeys and 11 storage checks pass. Real microphone acceptance remains pending.

- **[MyMind mobile redesign proposal — parked](Documentation/mymind-mobile/index.html)**: retained for later; existing UI remains active; separate from the existing-app screenshot gallery. [Screen mapping and native checkpoints](Documentation/MYMIND_MOBILE_REDESIGN.md).

- **[All screens by feature](Documentation/screen-gallery/index.html)**: searchable local gallery of 72 captures, with clear main-app, separate-preview and earlier-UI labels.

- **[Tonight’s review checklist](Documentation/EVENING_REVIEW_2026_11_25.md)**: photo, recording, shortcut and CarPlay screenshots, plus the next storage decision.

- [Horizontal CarPlay preview review](Documentation/CARPLAY_LANDSCAPE_REVIEW.md): eight Simulator screenshots, checked 5:3 layout and current limits.

- **[Visual mission map](Documentation/mission-map/index.html)**: open the local HTML file in your browser for milestones, architecture and branches.
- [Session efficiency report](Documentation/SESSION_EFFICIENCY_REPORT.md): measured workflow overhead and a more focused way to use each allowance window.

- **[Work and review index](Documentation/WORKSTREAMS.md)**: current feature status, separate branches/chats and CarPlay review instructions.

- [Latest-edit recovery review](Documentation/RECOVERY_JOURNAL_REVIEW.md): automatic selection, restart safety, evidence and next integration boundary.

- [Vault recovery and screen review](Documentation/VAULT_RECOVERY_REVIEW.md): proposed restart safety, connection/status sketches and the next bounded build.

- [Vault foundation review](Documentation/VAULT_FOUNDATION_REVIEW.md): what passed, actual generated alternatives and the next review gate.

- [Two-way Obsidian editing review](Documentation/OBSIDIAN_EDITING_REVIEW.md): next proposed foundation, conflict behaviour and approval scope. No live editing is connected yet.

- [Backup controls screenshot review](Documentation/BACKUP_CONTROLS_REVIEW.md): export, restore, recovered notes, cancellation and error states.

- [Local backup/restore review](Documentation/LOCAL_BACKUP_REVIEW.md): passing checks, real synthetic output and what remains to connect.

- [Portable storage review](Documentation/PORTABLE_STORAGE_REVIEW.md): approved direction and earlier synthetic contract example; the first foundation checkpoint is now implemented.

- [Mac feasibility result](Documentation/MAC_FEASIBILITY_REVIEW.md): isolated build passed; interface checks were interrupted and remain unverified.

- [Portable data and AI direction](Documentation/PORTABLE_DATA_AI_PLAN.md): keep folder exports and future MCP access compatible while checking inexpensive Mac reuse.

- [Edit, pin and Area screenshots](Documentation/INLINE_EDITING_REVIEW.md) cover the latest refinement.
- Priority and urgency are deferred. [Desktop access decision](Documentation/DESKTOP_ACCESS_DECISION.md): two-way Obsidian editing is required for the first usable release unless a low-effort Mac alternative is demonstrated and accepted; Areas, pins and media capture are part of the desktop comparison.

- [Pinning screenshots](Documentation/STAGE_7B_PINNING_REVIEW.md) show Pin, relaunch, search and Unpin.

- [Stage 7A Areas review](Documentation/STAGE_7A_AREAS_REVIEW.md) covers manual filing, filters and the review steps.

- [Stage 6B integration review](Documentation/STAGE_6B_INTEGRATION_REVIEW.md) covers transcription, search and Simulator checks.

- [Stage 6B transcription proposal](Documentation/STAGE_6B_TRANSCRIPTION_PLAN.md): engine choice, download/permission gates and the next test walkthrough.

- [Draft PRD](personal_knowledge_app_requirements_and_roadmap.md): long-term product intent, including the owner’s newer Share Sheet and browsing requirements; retained at its original location.
- [Stage 6A review](Documentation/STAGE_6A_REVIEW.md): implemented scope, actual test results, microphone limits and walkthrough.
- [Stage 6 voice plan](Documentation/STAGE_6_VOICE_PLAN.md): approved recording/save/playback, storage, permission and retention scope; 6B transcription remains separate.
- [Stage 5 review](Documentation/STAGE_5_REVIEW.md): current Simulator acceptance evidence and walkthrough.
- [Stage 4 review](Documentation/STAGE_4_REVIEW.md): current search/accessibility checks and owner walkthrough.
- [Stage 3B review](Documentation/STAGE_3B_REVIEW.md): verified behavior, test scope and remaining device gates.
- [Stage 3B design](Documentation/STAGE_3B_DESIGN.md): approved and implemented Share Sheet capability and replay-protection migration.
- [Image paste proposal](Documentation/IMAGE_PASTE_PROPOSAL.md): separate attachment/recovery design, not implemented.
- [Stage 3 storage plan](Documentation/STAGE_3_STORAGE_PLAN.md): approved local schema and proposed Share Sheet inbox design.
- [MVP implementation plan](Documentation/IMPLEMENTATION_PLAN.md): proposed screens, storage, review gates and latest tool checks.
- [Working roadmap](Documentation/ROADMAP.md): proposed one-day scope, review checkpoints, tool checks and blockers.
- [Canonical agent instructions](AGENTS.md): shared working rules for Codex, Claude and Cursor.
- [Claude entry point](CLAUDE.md): references the same instructions.

The initial prototype provides local text/URL capture, browse/edit and search. Stage 6A adds recording/save/playback implementation, verified with generated audio; real microphone acceptance is pending. Sync, AI and companion apps remain later reviewed work. This prototype does not satisfy the PRD's full M1 or public-release criteria.

## Local development

Open this folder as the project root in your editor. Codex should follow `AGENTS.md`; Claude should load `CLAUDE.md`, which imports it. In Cursor, use `AGENTS.md` as the project instructions; if it is not loaded automatically in your version, attach it to the chat before work. Keep shared rules in that one Markdown file.

Xcode 27.2, Swift 6.4.2, Git 2.54.0 and the iOS 27.2 Simulator runtime are available. The iPhone 18 Pro simulator has booted. The shell targets iPhone with a provisional minimum of iOS 18; the owner reports iOS 26.7.1 on the intended iPhone 15 Pro Max. No device signing, installation, dependency download or developer-directory change was performed by the agent.

Open `MyBrainApp.xcodeproj` in Xcode, choose the shared `MyBrainApp` scheme and an installed iPhone simulator, then Run. The library starts empty. Create a note, tap Save, then stop/relaunch the app to review persistence. Stage 2 sample notes were never durable and are not imported into your real library. Use synthetic content until export/restore is proven.

The latest editing refinement passed 57 unit tests and seven focused UI scenarios. Earlier Safari automation and a largest-text contrast finding remain open. See the [visual review](Documentation/STAGE_7B_PINNING_REVIEW.md) for this checkpoint and earlier review documents for their results. Build and run from the project root (replace the simulator ID if needed):

The Share Sheet UI tests use a separate synthetic host, which must be built/installed in the Simulator before running the complete test suite. It has no App Group/library access and is not part of the product:

```sh
xcodebuild -project MyBrainApp.xcodeproj -scheme MyBrainShareHost -configuration Debug -destination 'platform=iOS Simulator,id=04481929-BC7D-477C-9A3E-0B3CBD662062' -derivedDataPath /private/tmp/MyBrainApp-Stage3A-DerivedData CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- build
xcrun simctl install 04481929-BC7D-477C-9A3E-0B3CBD662062 /private/tmp/MyBrainApp-Stage3A-DerivedData/Build/Products/Debug-iphonesimulator/MyBrainShareHost.app
```

```sh
xcodebuild -project MyBrainApp.xcodeproj -scheme MyBrainApp -configuration Debug -destination 'platform=iOS Simulator,id=04481929-BC7D-477C-9A3E-0B3CBD662062' -derivedDataPath /private/tmp/MyBrainApp-Stage3A-DerivedData CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- build
xcodebuild -project MyBrainApp.xcodeproj -scheme MyBrainApp -configuration Debug -destination 'platform=iOS Simulator,id=04481929-BC7D-477C-9A3E-0B3CBD662062' -derivedDataPath /private/tmp/MyBrainApp-Stage3A-DerivedData -parallel-testing-enabled NO -collect-test-diagnostics never CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- test
```

The preview bundle identifier `local.mybrainapp.preview` is provisional. A real iPhone run requires separately verified signing and device access. No cloud or speech-recognition capabilities are enabled. The main app declares microphone usage and requests access only when Record is tapped; Simulator-host permissions and actual capture remain unverified. The app and Share extension use the approved local App Group. The V6 store lives at `Application Support/MyBrain/Library.sqlite` inside the app sandbox. Do not delete/reinstall the app to refresh a build; normal Run retains its data. Unsaved text editor drafts are not autosaved across termination. Recording journals retain recoverable unsaved audio; interrupted, unfinalized audio may be unplayable. Saved originals are retained without automatic deletion.

## Data and repository hygiene

Use synthetic test notes only. Keep private notes, audio, exports, credentials and signing material out of Git. All project documentation must use Markdown (`.md`). No open-source licence has been selected; public sharing is a later decision.

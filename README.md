# MyBrainApp

Jot is a native iPhone prototype for capturing and finding personal knowledge offline.

**Status: Stage 6A implemented for review, 3 November 2026.** Recording controls, local audio storage/recovery, optional titles and playback are implemented. Latest passing results cover 34 storage/playback tests and nine focused UI journeys using generated audio; actual microphone input, real permission prompts and phone behavior are not verified. The Release Simulator build passes. One largest-text contrast audit finding and the prior Safari automation issue remain open. See [Stage 6A review](Documentation/STAGE_6A_REVIEW.md). Transcription, backup, sync and other later features remain unimplemented. Earlier owner reviews remain pending. The owner has now requested a PR of the work so far; Stage 6B is scoped in a separate proposal before implementation.

## Start here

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

The initial prototype provides local text/URL capture, browse/edit and search. Stage 6A adds recording/save/playback implementation, verified with generated audio; real microphone acceptance is pending. Transcription, sync, AI and companion apps remain later reviewed work. This prototype does not satisfy the PRD's full M1 or public-release criteria.

## Local development

Open this folder as the project root in your editor. Codex should follow `AGENTS.md`; Claude should load `CLAUDE.md`, which imports it. In Cursor, use `AGENTS.md` as the project instructions; if it is not loaded automatically in your version, attach it to the chat before work. Keep shared rules in that one Markdown file.

Xcode 27.2, Swift 6.4.2, Git 2.54.0 and the iOS 27.2 Simulator runtime are available. The iPhone 18 Pro simulator has booted. The shell targets iPhone with a provisional minimum of iOS 18; the owner reports iOS 26.7.1 on the intended iPhone 15 Pro Max. No device signing, installation, dependency download or developer-directory change was performed by the agent.

Open `MyBrainApp.xcodeproj` in Xcode, choose the shared `MyBrainApp` scheme and an installed iPhone simulator, then Run. The library starts empty. Create a note, tap Save, then stop/relaunch the app to review persistence. Stage 2 sample notes were never durable and are not imported into your real library. Use synthetic content until export/restore is proven.

The complete suite now contains 34 storage/presentation/audio tests and 16 UI scenarios. Stage 6A's latest passing results cover all 34 unit/integration checks and nine selected UI journeys. A largest-text contrast finding and the earlier Safari keyboard-focus automation issue remain open; full-suite results must not be described as fully green. The [Stage 6A review](Documentation/STAGE_6A_REVIEW.md) identifies fixtures and untested real microphone/device behavior. Build and run from the project root (replace the simulator ID if needed):

The Share Sheet UI tests use a separate synthetic host, which must be built/installed in the Simulator before running the complete test suite. It has no App Group/library access and is not part of the product:

```sh
xcodebuild -project MyBrainApp.xcodeproj -scheme MyBrainShareHost -configuration Debug -destination 'platform=iOS Simulator,id=04481929-BC7D-477C-9A3E-0B3CBD662062' -derivedDataPath /private/tmp/MyBrainApp-Stage3A-DerivedData CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- build
xcrun simctl install 04481929-BC7D-477C-9A3E-0B3CBD662062 /private/tmp/MyBrainApp-Stage3A-DerivedData/Build/Products/Debug-iphonesimulator/MyBrainShareHost.app
```

```sh
xcodebuild -project MyBrainApp.xcodeproj -scheme MyBrainApp -configuration Debug -destination 'platform=iOS Simulator,id=04481929-BC7D-477C-9A3E-0B3CBD662062' -derivedDataPath /private/tmp/MyBrainApp-Stage3A-DerivedData CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- build
xcodebuild -project MyBrainApp.xcodeproj -scheme MyBrainApp -configuration Debug -destination 'platform=iOS Simulator,id=04481929-BC7D-477C-9A3E-0B3CBD662062' -derivedDataPath /private/tmp/MyBrainApp-Stage3A-DerivedData -parallel-testing-enabled NO -collect-test-diagnostics never CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- test
```

The preview bundle identifier `local.mybrainapp.preview` is provisional. A real iPhone run requires separately verified signing and device access. No cloud or speech-recognition capabilities are enabled. The main app declares microphone usage and requests access only when Record is tapped; Simulator-host permissions and actual capture remain unverified. The app and Share extension use the approved local App Group. The V3 store lives at `Application Support/MyBrain/Library.sqlite` inside the app sandbox. Do not delete/reinstall the app to refresh a build; normal Run retains its data. Unsaved text editor drafts are not autosaved across termination. Recording journals retain recoverable unsaved audio; interrupted, unfinalized audio may be unplayable. Saved originals are retained without automatic deletion.

## Data and repository hygiene

Use synthetic test notes only. Keep private notes, audio, exports, credentials and signing material out of Git. All project documentation must use Markdown (`.md`). No open-source licence has been selected; public sharing is a later decision.

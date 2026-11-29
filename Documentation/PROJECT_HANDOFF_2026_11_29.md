# Jot / MyBrainApp — complete engineering handoff

29 November 2026 · Prepared for continuing in another editor, AI tool or development environment. This is a source/status handoff, not a claim that the app is release-ready. Documentation/source inspection was performed today; earlier build/test results below were not rerun for this documentation task.

## 1. Where everything lives

**Main project folder:** `/Users/mauve/Library/Mobile Documents/iCloud~md~obsidian/Documents/MyBrainApp`

The product is called **Jot**. The folder, Xcode project and GitHub repository still use **MyBrainApp**. If “chart project” means the progress chart, its folder is `Documentation/mission-map` inside the main project. There is no separate chart application or server.

| Working copy | Absolute folder | Local branch |
| --- | --- | --- |
| Main iPhone app, data work, coordination | `/Users/mauve/Library/Mobile Documents/iCloud~md~obsidian/Documents/MyBrainApp` | `milestone/native-mvp-stage-6a` |
| Photos/video foundation | `/Users/mauve/.codex/worktrees/media-capture-plan/MyBrainApp` | `codex/media-capture-plan` |
| Phone recording/shortcuts/Control Centre | `/Users/mauve/.codex/worktrees/voice-shortcuts-plan/MyBrainApp` | `codex/voice-shortcuts-plan` |
| Car capture | `/Users/mauve/.codex/worktrees/car-capture-feasibility/MyBrainApp` | `codex/car-capture-feasibility` |

These working copies contain uncommitted files. Branch names alone do not preserve those files. Cloning GitHub or creating fresh worktrees will not reproduce the latest work. Do not delete, reset or replace these folders.

## 2. What is actually on GitHub

Public repository: [sharmishthabalwan/MyBrainApp](https://github.com/sharmishthabalwan/MyBrainApp).

**No, all code is not pushed.** Live read-only verification on 29 November found:

| Remote branch | Commit | Meaning |
| --- | --- | --- |
| `main` | `231d2757e78def411afbd460eb88e948a5c1c8d7` | PR #2 merged: rename the iPhone app to Jot; includes earlier PR #1 baseline |
| `milestone/native-mvp-stage-6a` | `97e97d5136523a7b5d8aac33bcf381f779658b27` | Earlier native MVP baseline |
| `codex/jot-app-name` | `1e22b1c19c33d04ee5f9df67144c736b44733d8b` | Rename branch |

The local working copies are based on `d7a62bd` (PR #1 merge) plus substantial uncommitted work. Remote `main` advanced independently with PR #2. It has not been pulled/merged during this handoff. Direct remote-tree inspection confirms that V6, `Transcript.swift`, the mission map and screen gallery are absent from remote `main`; local `LibraryView.swift` differs. The media/voice/car branches are not listed among remote branches.

Publication must be a separate reviewed step: curate app-only changes, exclude personal research/recordings/credentials, reconcile the rename commit and push small PRs. Do not use `git add .` in the current mixed folder. No commit, fetch, merge or push was performed for this handoff.

## 3. Product and engineering rules to retain

- Native iPhone, local-first capture. Saving notes/audio must work without a server or paid account.
- Titles are optional. Untitled text notes preview their body; links are clickable inline.
- Tap saved content to edit; Back saves edits. Icon-only top-right pin. Pinned notes group above regular notes, with latest text edits first by default. Manual multi-Area assignment; no Unsorted badge on home cards.
- Priority/urgency and the MyMind redesign are parked. Existing native appearance remains active.
- Phone recording: tap starts; no hold/slide/lock. Pause immediately; paused playback and Resume; Delete requires confirmation; primary recording action becomes Save. Preserve existing interruption/background protection until separately reviewed.
- Support ten photos per note and videos up to 60 seconds, both configurable. Implementation is not fully integrated yet.
- Two-way Obsidian editing is required for the first usable release unless the owner accepts a demonstrated low-effort Mac alternative. Export alone does not satisfy this.
- Latest complete edit from either editor wins automatically; privately retain replaced versions. No conflict-choice inbox. Clock/mtime ordering is best effort, not guaranteed real-world chronology.
- Future folder/MCP access for AI reflection/categorisation remains intended. No AI uploads, remote enrichment, automatic transcription service or MCP server is enabled.
- Original audio must survive failed transcription. AI must not silently rewrite original text.
- Work in small reviewable increments; explain scope and owner test steps before implementing. No installations, paid/account/signing changes or publication without approval. Do not treat the PRD as blanket authorisation.

Canonical instructions: [AGENTS.md](../AGENTS.md). [CLAUDE.md](../CLAUDE.md) imports the same instructions; Cursor should use AGENTS.md. Some sections record historical boundaries; later explicit owner decisions and dated reviews supersede them. In particular, the typed 25 November voice requirements supersede the older hold/lock/pending-narration text.

## 4. Architecture

```mermaid
flowchart TD
    UI[SwiftUI: All / Areas / Insights placeholder] --> Store[LibraryStore: presentation and actions]
    Store --> Repo[NoteRepository: sole database writer]
    Repo --> DB[(Core Data / SQLite · V6)]
    Repo --> Audio[AudioVault actor: original AAC files + draft journal]
    Share[Share extension] --> Inbox[App Group file inbox]
    Inbox --> Store
    Store --> Speech[TranscriptionService / Apple engine]
    Speech --> TP[TranscriptPersistence]
    TP --> DB
    Repo --> Backup[Portable snapshot export / clean restore]
    Backup --> Folder[User-selected folder / separate recovered library]
    Future[Isolated vault codec / latest-edit selector / journal] -. pending adapters .-> Repo
    Future -. pending integration .-> Obsidian[Live Markdown folder / Obsidian]
    Voice[Separate phone / Control Centre preview] -. reviewed integration next .-> UI
    Media[Separate photo preview] -. integration pending .-> UI
    Car[Separate CarPlay/widget preview] -. real capability gates .-> UI
```

Solid arrows describe integrated responsibilities; dashed links are pending integration. No backend, CloudKit sync, remote AI service or dependency manager is required by the current main app.

### Native UI and state

Swift/SwiftUI with Foundation, Core Data, AVFoundation, Speech and CryptoKit. The Xcode project is maintained directly; the current app does not depend on third-party packages. iPhone deployment minimum is iOS 18; the Apple transcription implementation requires iOS 26 and compatible installed assets.

`MyBrainApp.swift` owns `LibraryStore`, tabs and lifecycle. `LibraryView.swift` handles browsing/search/filter/sort and capture navigation. Areas have their own tab. `InsightsTabView.swift` is a placeholder, not AI reflection. `LibraryStore` coordinates async repository actions and publishes view state; storage stays behind explicit boundaries.

### Data model and persistence

`NoteRepository` is the single database writer. It uses `NSPersistentContainer`, SQLite and a private background context; the facade is `@MainActor` and database work uses `context.perform`. Value snapshots, not managed objects, cross the boundary. Save operations use revisions to detect stale edits; draft/error handling preserves user input rather than resetting the store.

Active model: `App/Persistence/MyBrainModel.xcdatamodeld/MyBrainModelV6.xcdatamodel` selected by `.xccurrentversion`.

| Version | Purpose |
| --- | --- |
| V1 | Local text notes |
| V2 | Share capture/replay protection |
| V3 | Original audio asset metadata |
| V4 | Separate transcripts and attempts |
| V5 | Area definitions and memberships |
| V6 | Pinning |

A `Note` contains UUID, title/body, original captured text, source URLs, creation/update times, revision/schema fields, capture provenance, optional single `AudioAsset` and pin state. Area memberships are stored separately. Transcripts carry note/audio identity, original checksum, engine/locale, attempt ID, status, text and completion/failure metadata. This is not yet the proposed multiple-recording model.

Runtime data lives in the app sandbox, **not the source repository**:

- `Application Support/MyBrain/Library.sqlite` plus SQLite companion files.
- `Application Support/MyBrain/Audio/Files/<UUID>.m4a` for saved originals.
- `Application Support/MyBrain/Audio/Staging/` for recording files and JSON recovery journals.
- Separate `RecoveredLibraries` hierarchy for durable read-only restored libraries.
- App Group inbox for Share Sheet envelopes; the extension does not write the main SQLite store.

### Capture, speech and backup flows

**Text:** editor → LibraryStore → revision-checked repository transaction → refresh. Saved-note inline editing uses the existing model; failed writes retain editable content.

**Share:** text/URL provider → validated capture envelope → durable shared inbox → app import → digest/identity replay protection. Image paste remains a separate proposal.

**Audio:** recording controller/session → journaled staging → validate AAC/checksum/size → publish original → save note metadata → acknowledge journal. Save/recovery boundaries prevent retries from creating duplicate notes. Main model supports one recording per note. The improved controls are still an isolated overlay.

**Transcription:** explicit saved-note Transcribe → availability check → Apple `SpeechTranscriber`/`SpeechAnalyzer` using already-installed assets → source/attempt-checked separate transcript write → searchable text. Default pilot language is English (India). Missing assets/device support produce an honest unavailable state; no model download or server fallback. Parakeet is not installed/integrated. Automatic reconnect jobs are proposed, not active.

**Backup:** snapshot committed notes/Areas/pins/transcripts/audio → JSON manifest plus Markdown/audio files and checksums → staged publication to a new destination. Restore validates into a new staging library and publishes separately; it does not replace the running library. Native controls provide one-operation folder access and read-only recovered-library browsing. Scheduled iCloud delivery and live folder reconciliation remain pending.

**Obsidian foundation:** bounded Markdown/frontmatter codec → pure planner → automatic latest-edit selector → retained-version journal and restart runner. Unknown frontmatter is preserved within supported codec bounds. These sources are not linked to the live Xcode app. Production repository transactions, trusted folder observations, persistent connection/bookmark lifecycle and status UI remain to be built/reviewed.

## 5. Coding map

Paths below are relative to the main project unless a feature working copy is specified.

| Responsibility | Main files / folders |
| --- | --- |
| App startup, tabs, state | `App/iOS/MyBrainApp.swift`, `LibraryStore.swift` |
| Browse, note editing, links | `App/iOS/LibraryView.swift`, `NoteEditorView.swift`, `NoteDetailView.swift`, `InlineNoteEditing.swift`, `NoteTextView.swift` |
| Areas and pins | `App/iOS/AreasTabView.swift`, `NoteAreaField.swift`; `App/Persistence/AreaPersistence.swift`; `NoteRepository.swift`; `App/Domain/Note.swift` |
| Audio UI/session/files | `App/iOS/RecordingView.swift`, `RecordingController.swift`, `AudioSessionControl.swift`, `AudioPlaybackView.swift`; `App/Audio/AudioVault.swift` |
| Domain/search | `App/Domain/Note.swift`, `AudioAsset.swift`, `Transcript.swift`, `NoteSearchQuery.swift` |
| Database/model | `App/Persistence/NoteRepository.swift`, `MyBrainModel.xcdatamodeld` |
| Share capture | `App/ShareExtension/ShareViewController.swift`; `App/Shared/CaptureEnvelope.swift`, `CaptureInbox.swift`, `SharePayloadLoader.swift`, `MyBrain.entitlements` |
| Transcription | `App/Transcription/AppleTranscriptionEngine.swift`, `TranscriptionService.swift`, `TranscriptPersistence.swift`; `App/iOS/TranscriptSection.swift` |
| Backup/restore | `App/Persistence/LocalBackup.swift`, `PortableLibrary.swift`, `PortablePersistence.swift`, `BackupFolderTransfer.swift`; `App/iOS/BackupModel.swift`, `BackupView.swift` |
| Isolated Markdown/recovery | `App/Interoperability/VaultDocument.swift`, `VaultPlanner.swift`, `VaultRecovery.swift`, `VaultJournal.swift` |
| Automated coverage | `Tests/Unit`, `Tests/UITests`, `Tests/Interoperability`, `Tests/Support`, `Tests/ShareHost` |
| Build configuration | `MyBrainApp.xcodeproj/project.pbxproj`, shared schemes, Info.plist and entitlements |

Feature source locations:

- **Media working copy:** `Prototypes/MediaCapture/` — MediaTypes, MediaSettings, PhotoStore, checks; `iOS/` holds preview model/views, UI tests and temporary-project preparer. Photo storage/UI is isolated; video UI is not complete.
- **Voice working copy:** `Prototypes/PhoneRecording/` — replacement recording controller/view, tests and native AAC probe. `VoiceShortcuts/` — router, navigation state, App Intent and tests. `ControlCentre/` — real WidgetKit control and tests. `UnifiedVoiceIntegration/prepare.py` composes all overlays over a supplied main source snapshot with separate identifiers; it records hash provenance.
- **Car working copy:** `Prototypes/CarVoiceCapture/` — coordinator and isolated checks. `Native/` contains `JotCarPreview.xcodeproj`, SwiftUI preview, genuine CarPlay scene/template, WidgetKit extension and UI tests. This is a reviewable native preview, not proven real-car recording.

Do not copy a feature branch’s older entire App folder over the newer main App folder. Apply the intended overlay/patch only after reviewing changes and migration boundaries.

## 6. Progress and evidence

These counts describe specific historical runs and overlap; do not add them into a release-completion percentage.

| Workstream | Current evidence | Remaining |
| --- | --- | --- |
| Text, Share Sheet, search | Integrated; staged Simulator/unit/UI reviews | Physical device; earlier Safari focus automation remains unreliable |
| Original audio | Integrated save/playback/recovery; synthetic fixtures tested | Actual mic/permission/offline phone acceptance |
| Apple transcription | Integrated manual pilot; 46 unit + four selected UI checks at 6B checkpoint | Real speech accuracy/airplane mode and supported assets |
| Areas, pins, inline editing | Integrated V5/V6; 57 unit + seven focused UI scenarios at refinement checkpoint | Owner/device acceptance; older accessibility contrast finding |
| Backup controls | Integrated; 75 unit/integration checks, four focused UI checks across runs, Release build | Actual iCloud/provider/phone behaviour; no active-library adoption |
| Vault codec/recovery | Isolated: 42 foundation + 51 recovery checks including 12 process-exit cases | Real repository/folder adapters and live Obsidian integration |
| Combined voice controls/entry | 28 Nov isolated build: seven UI journeys + 11 storage tests; 16 screenshots | Review/main integration; real mic paused AAC continuity and hardware routes |
| Photos | Isolated: 22 foundation checks; four photo UI journeys and heading fix regression | Main integration; short-video capture/player |
| Car capture | 25 state checks; native target builds; 5:3 preview journey with eight screenshots | Eligibility/real CarPlay host, microphone/voice engine, actual widget host |
| Mac | Earlier isolated build succeeded; UI verification interrupted | No accepted complete Mac app or shared sync |
| AI/CloudKit/Watch/Android Auto | Roadmap/proposals | Not implemented as working product features |

Primary evidence entry points: [WORKSTREAMS.md](WORKSTREAMS.md), [UNIFIED_VOICE_REVIEW.md](UNIFIED_VOICE_REVIEW.md), [BACKUP_CONTROLS_VERIFICATION.md](BACKUP_CONTROLS_VERIFICATION.md), [RECOVERY_JOURNAL_VERIFICATION.md](RECOVERY_JOURNAL_VERIFICATION.md), [CARPLAY_LANDSCAPE_REVIEW.md](CARPLAY_LANDSCAPE_REVIEW.md). Feature-specific reviews live in the corresponding working copy’s Documentation folder. Temporary `.xcresult` files can disappear; retained review Markdown/screenshots and reproducible sources are the durable handoff.

## 7. Progress map and every HTML experience

| Artifact | Relative path | What it is / how to move it |
| --- | --- | --- |
| Space-themed progress and architecture map | `Documentation/mission-map/index.html` | Local HTML/CSS/JS with embedded `DATA` milestones/branches; open in a browser. Data is manually maintained, not live Git tracking. Some links use original absolute paths. |
| All captured screens by feature | `Documentation/screen-gallery/index.html` | 72 actual screenshots, 14 groups, 10 planned states; copy the entire folder including `assets`. `SCREEN_INDEX.md` maps sources. `build_gallery.py` regenerates using original source paths, which need adjustment elsewhere. |
| MyMind-inspired mobile proposal | `Documentation/mymind-mobile/index.html` | 12 simulated surfaces, not a working app. **Parked.** Copy its folder; no native redesign was applied. |
| Latest combined voice screenshots | `Documentation/Images/UnifiedVoice/` | 16 actual Simulator screenshots; linked from UNIFIED_VOICE_REVIEW.md. They supplement the older gallery. |
| Other checkpoint screenshots | `Documentation/Images/` and each feature’s `Documentation/Images/` | Disposable review material; keep with the Markdown that references it. |

The HTML files are review artifacts; they do not store real notes or replace the SwiftUI app. No Figma file was created for this work. No web deployment is needed. Open locally in a browser supporting file URLs; no server/package installation is required. Links to this Mac’s paths must be rebased after relocation.

## 8. Build, test and resume

Current project instructions report Xcode 27.2, Swift 6.4.2 and iOS 27.2 Simulator; these versions were not rechecked today. A new Mac must verify its own toolchain/runtime. No tool installation is authorised by this handoff.

1. Read this document, root AGENTS.md, README.md and Documentation/ROADMAP.md, then the root PRD and latest relevant review. Keep the PRD in place.
2. Preserve the current dirty working copies. On another computer, use the source archive rather than GitHub alone; inventory snapshots before editing.
3. Open `MyBrainApp.xcodeproj`, shared scheme `MyBrainApp`, an installed iPhone Simulator. Do not uninstall the regular app or delete its sandbox to refresh code.
4. Use disposable content. Unit/integration tests are under Tests/Unit; focused UI classes are under Tests/UITests. Share tests require the separate MyBrainShareHost test host. Inspect README for commands; replace old device IDs with an available Simulator.
5. Isolated vault checks: run `python3 Tests/Support/run_vault_foundation_checks.py` and `python3 Tests/Support/run_vault_recovery_checks.py` after inspecting their supported options/environment. These do not validate production live sync.
6. Combined voice: run the voice working copy’s `Prototypes/UnifiedVoiceIntegration/prepare.py --source <main-project-folder>`. It generates a temporary separate-identity Xcode project, not a main-app patch. Main V6 is retained. Native car preview has its own Xcode project. Read the feature README before building.
7. Reproduce the narrow relevant checks after changes. Do not claim actual microphone, offline accuracy, real CarPlay or CloudKit from a fixture/build pass.

### Recommended next reviewed work

First decide how to preserve/publish current local work and reconcile remote PR #2. Then review/integrate the combined phone controls as a bounded milestone. Keep photo integration separate. Multi-audio plus automatic jobs require the reviewed storage/backup/migration scope in MULTI_AUDIO_AND_AUTOTRANSCRIPTION_PLAN.md. Obsidian production adapters require a separate disposable pilot. Car release eligibility and microphone acceptance remain explicit gates.

### Copy into a new engineering chat

> Continue Jot from PROJECT_HANDOFF_2026_11_29.md. Inspect the provided main source and three feature snapshots; GitHub alone is incomplete. Read root AGENTS.md/README/ROADMAP and relevant dated reviews. Preserve uncommitted work and existing data. Report the integrated versus isolated state first. Keep MyMind redesign and priority/urgency parked. Do not add dependencies, change schema/accounts/signing, merge, commit or publish without the applicable approval. Propose one small next checkpoint with test steps and wait at its review boundary.

## 9. Portable archive

The companion `Jot-Handoff-2026-11-29.zip` is a curated **source snapshot**, not a Git clone, app binary or user-data backup. It contains:

- `MainProject/`: app/test/Xcode sources, project instructions, PRD, all project documentation, HTML and image assets.
- `FeatureWorkstreams/{media-capture-plan,voice-shortcuts-plan,car-capture-feasibility}/`: each feature’s Prototypes and relevant local reviews/images. These are overlays/standalone prototypes, not merged app trees.
- `HANDOFF.md`: this document, plus `SOURCE_MANIFEST.json` with original paths and SHA-256 checksums for included files.

It excludes `.git`, personal research, real recordings, app sandboxes/databases, credentials, signing material, build outputs, tool caches and the unrelated transcription-comparison experiment. Git history remains available from GitHub/original folders. The snapshots preserve file contents but not separate-worktree Git metadata. Archive links/scripts may still contain original absolute paths; update them deliberately on the destination machine. The HTML gallery’s own copied assets remain portable.

No build/test was rerun for this handoff; archive integrity and source matching are verified separately. No application source was changed.

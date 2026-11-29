# Product Requirements & Engineering Roadmap

**Offline-first personal knowledge system**

- Document status: Draft for user review
- Version: 0.4
- Date: 01 November 2026
- Purpose: Vet scope, requirements, architecture and milestones before implementation

> This Markdown file is the canonical, GitHub-friendly version of the requirements document. The DOCX is provided as an editable review copy.

PRODUCT REQUIREMENTS
& ENGINEERING ROADMAP

Offline-first personal knowledge system

A review-ready product and technical plan for an Apple-first application, designed for eventual Android portability.

| Document status | Version | Date | Purpose |
| --- | --- | --- | --- |
| Draft for user review | 0.4 | 01 Nov 2026 | Vet scope, requirements, architecture and milestones before implementation |

## Executive summary

Build a personal knowledge system that makes capturing information effortless, preserves it reliably offline, and helps the user discover connections across their notes. The iPhone is the primary application. iPad is a supported companion experience. Apple Watch and CarPlay are deliberately narrow, voice-first capture surfaces. A native macOS application is preferred but P1; macOS data access and compatibility must be designed into the foundation from day one.

The product combines two UX inspirations without copying either product: MyMind's low-friction, visually calm mobile capture and browsing; and Obsidian's desktop depth, interconnected notes, backlinks, search and knowledge graph.

This document is a proposal, not an instruction to start coding. It distinguishes confirmed product intent from technical assumptions and platform risks that must be validated in M0.

## How to read this document

- P0: Required for the initial product definition and first dependable release. Implementation may be sequenced, but the requirement cannot be silently dropped.
- P1: Important follow-on capability. Architecture must anticipate it, but it need not block the first iPhone release.
- Future: Deliberately deferred, with portability preserved where reasonable.
- Gate / feasibility item: A capability that depends on platform behaviour, entitlement, device support or prototype evidence.
- Recommendation: A proposed implementation choice, not an immutable requirement.
## 1. Product vision and positioning

### 1.1 Product vision

A private, offline-first personal knowledge system that captures thoughts and information with almost no friction, automatically enriches and connects them, and keeps the user's knowledge accessible across their Apple devices.

### 1.2 Product promise

- Capture now; organise later—or let the system suggest an organisation.
- Never lose the original thought because a network, AI service or sync operation failed.
- Make connections between notes discoverable without forcing a rigid second-brain methodology.
- Keep the user's data portable, exportable and under their control.
### 1.3 Product experience by platform

| Surface | Inspiration / role | Priority | Intended experience |
| --- | --- | --- | --- |
| iPhone | MyMind-inspired primary capture and browse | P0 | Fast voice/text capture, visual cards, automatic enrichment, search, manual organisation and note detail. |
| iPad | Expanded iOS experience | P1 | Responsive layout for browsing, editing and organising; no separate data model. |
| Apple Watch | Hands-free capture tool | P0 scope; feasibility gate | Voice-triggered audio capture, durable local save, queued transfer. No note management. |
| CarPlay | Hands-free capture tool | P0 scope; entitlement gate | Voice-first capture and audio confirmation only, if Apple permits the integration. |
| macOS | Obsidian-inspired knowledge workspace | P1 UI; P0 architecture readiness | Native app preferred: powerful search, editing, backlinks, graph, keyboard navigation and offline access. |
| Android | Future native client | Future | Kotlin-native app using portable domain contracts and a non-Apple sync strategy. |

## 2. Product principles and scope boundaries

### 2.1 Non-negotiable principles

- Local-first: a note is committed to local storage before cloud sync, AI enrichment or any non-essential work.
- Offline capture: the iPhone must support voice capture, typing and paste without network access.
- Audio durability: for voice capture, preserve the original audio when possible; transcription failure must not destroy the recording.
- Original-content integrity: AI may suggest metadata and derived content, but must not silently rewrite the original note.
- Asynchronous intelligence: AI enrichment is a background enhancement, never a prerequisite to save or read a note.
- User agency: manual folders, tags and organisation remain available and authoritative to the user.
- Portability: notes and metadata must be exportable in documented, non-proprietary formats.
- Platform-native UX: share domain logic where appropriate, but do not force one interface across iPhone, Mac, Watch and CarPlay.
- Cross-client repository: the same Git repository must be understandable and usable with Codex, Claude and Cursor; avoid tool-specific project lock-in.
### 2.2 Offline capture vs hands-free capture

These are separate requirements and must be specified and tested separately.

| Requirement | Meaning | Applies to |
| --- | --- | --- |
| Offline capture | The app can accept and durably save input without internet. It does not imply that every transcription language is available offline. | iPhone P0; Watch audio preservation target; Mac offline access P1. |
| Hands-free capture | The user can invoke, dictate and finish a capture with voice and without needing to touch the device during the interaction. | Watch and CarPlay product scope. |
| Offline AI | LLM classification, embeddings and graph reasoning run without a network connection. | Not guaranteed for initial release; separate future/optional capability. |

### 2.3 Explicitly out of scope for Watch and CarPlay

- Browsing or searching existing notes
- Editing note text
- Manual tagging, folders or classification
- Viewing the knowledge graph
- General-purpose settings or account management
- Complex multi-step workflows
A complication, app icon or touch interaction may be offered as an optional fallback if platform rules require it, but the intended Watch/CarPlay interaction is voice-first and hands-free. Do not make an unverified promise that Siri can launch and sustain a recording session in every state.

## 3. Users and primary jobs to be done

| User job | Desired outcome | Success signal |
| --- | --- | --- |
| Capture a thought quickly | Speak or type and trust it is saved immediately. | Capture takes few steps; note is available offline immediately. |
| Capture while away from phone | Use Watch or Car interface without handling the device. | Audio is preserved and eventually appears in the main knowledge base. |
| Drop in copied information | Paste text and keep source/context if provided. | Pasted content is saved without formatting loss that matters. |
| Find something remembered vaguely | Search by exact phrase, topic or meaning. | Relevant notes surface without knowing the original wording. |
| Make sense of accumulated notes | See suggested topics, entities and related notes. | Useful AI suggestions with low noise and clear provenance. |
| Build a durable personal knowledge base | Link notes and revisit themes over time. | Backlinks, relationships and graph views expose useful connections. |
| Trust data across devices | Use the same knowledge base on iPhone and later Mac. | Sync is understandable, conflict-safe and recoverable. |

## 4. Functional requirements

### 4.1 Capture and note lifecycle — P0

| ID | Requirement | Acceptance criteria |
| --- | --- | --- |
| CAP-01 | Create a note by typing. | User can create, edit and save plain-text/rich-text-compatible content offline. |
| CAP-02 | Create a note by pasting copied text. | Paste works from system clipboard; content is persisted locally before any enrichment. |
| CAP-03 | Create a note by voice-to-text. | On-device recognition is requested where supported; note save does not depend on network. |
| CAP-04 | Preserve source audio where configured. | Audio file is stored locally with a stable note/recording relationship; failed transcription does not delete audio. |
| CAP-05 | Show capture state clearly. | User can distinguish recording, transcribing, saved, sync pending and error states. |
| CAP-06 | Edit and delete notes. | Edits update metadata and revision timestamps; deletion is recoverable for a defined retention window or export/backup path. |
| CAP-07 | Save quickly and reliably. | Local persistence completes before AI or cloud work is queued; failures are surfaced, not silently discarded. |
| CAP-08 | Record capture provenance. | Store creation time, source device/platform and capture method where available. |

### 4.1.1 iOS Share Sheet extension — P0 (CAP-09)

Support external capture of plain text, URLs, and text accompanied by a URL through the iOS Share Sheet. Include this in the first iPhone MVP as well as PRD M1. Preserve the supplied text and original URL; fetching a webpage, link previews, AI and sync are optional later work and must never block saving.

Acceptance criteria:

- The extension is offered for supported text/URL payloads and lets the user review the supplied content, Save or Cancel. Unsupported or empty input produces a clear validation state rather than a blank note.
- Saving works offline without an account or launching the containing app. Confirm success and complete the extension request only after durable local persistence; the note is available when the app next opens and remains after app termination and device restart.
- Store a stable capture ID, timestamps and Share Sheet provenance. Repeated Save taps or replay of the same capture transaction produce one note; intentionally sharing the same content again may create a separate note.
- Cancel before Save creates no note. A failed save shows an error and retains input for retry while the extension is active. An interrupted transaction must leave either a complete durable capture or no success indication, never a partially saved note reported as saved.

Dependencies: extension target and activation rules for supported text/URL types; App Group shared-container entitlement and signing validation; reviewed cross-process persistence design (shared store or durable inbox with idempotent import); data protection, concurrency and migration handling. Decide and document payload/size limits and error behaviour before implementation. Schema, storage-location and entitlement changes require plan review; this requirement does not authorize those changes.

Test cases: share Unicode/multiline text from a text host, a Safari URL, and combined text/URL in airplane mode with the containing app terminated; save, reopen the app, terminate/relaunch and restart the device, and verify exact content, URL and one note per transaction. Test Cancel, empty/unsupported payloads, declared size limits, repeated Save, retry after injected persistence failure, extension termination before/after commit, and simultaneous app/extension writes. Use synthetic content and verify real-device host-app behaviour separately from simulator results.

### 4.1.2 iPhone voice shortcuts — P1 (CAP-10)

On iPhone 15 Pro Max, let the user configure the Action Button and a Control Center shortcut/control to initiate voice capture through App Intents. Deliver in M2 after M1's durable voice pipeline; these shortcuts do not block the first iPhone MVP.

Acceptance criteria:

- Both configured entry points start the same voice-capture workflow offline, with visible recording state and accessible Stop/Save controls. Save audio before transcription; unavailable transcription does not lose audio.
- Provide setup guidance for each entry point. Request microphone permission transparently; denied permission or a restricted device state produces a clear explanation and supported route into the app, without claiming recording has begun.
- Repeated invocation during an active session does not start duplicate recordings. Document and test foreground, background, app-not-running and locked-device behaviour; any required unlock or foreground transition is explicit.

Dependencies: M1 recording, interruption handling and durable audio persistence; App Intents integration (evaluate `AudioRecordingIntent`); Shortcuts configuration for the Action Button; a supported Control Center integration (evaluate WidgetKit controls backed by App Intents); validated deployment/API availability, microphone permission and audio-session lifecycle on the actual iPhone/OS. Do not assume unrestricted background or locked-device microphone access.

Test cases: on a real iPhone 15 Pro Max, configure and invoke each entry point in airplane mode with the app foregrounded, backgrounded, terminated and the device locked; record allowed behaviour and required transitions. Test first-use/denied permission, repeated invocation, interruption, unavailable transcription and save failure. Stop/save, relaunch and verify audio survives with one recording per session. Test unavailable OS/API paths and retain normal in-app capture.

### 4.1.3 Phone audio clarification · 25 November 2026

Tap Record starts immediately; no hold/lock gesture. Show duration/waveform, instant Pause, paused playback/Resume, confirmed Delete, and the same primary control changed to Save. Saving creates a normal editable note; adding further audio recordings to that note must be supported. Saved audio should be transcribed automatically and asynchronously when internet becomes available, retaining originals and exposing pending/failure state. This does not authorise uploading recordings or silently changing the installed-assets-only engine. [Exact scope, storage dependencies and acceptance cases](Documentation/PHONE_RECORDING_REQUIREMENTS_2026_11_25.md). Multiple audio attachments and automatic processing require their concrete storage/queue checkpoint; no migration or new provider is activated by this PRD update.

### 4.2 Offline speech-to-text — P0

- Use Apple's on-device speech recognition capability where the chosen locale/device supports it; explicitly request on-device recognition rather than silently falling back to server processing.
- Check runtime support for the requested locale and device. Do not assume English (India), every language, or every OS release has on-device recognition.
- If offline transcription is unavailable, offer a clear fallback: save audio locally and mark transcription pending/unavailable; never imply that transcription succeeded.
- Support start, pause/resume if technically reliable, stop, cancel and retry states.
- Handle microphone permission denial, speech permission denial, interruptions, incoming calls, app suspension, low storage and recognition errors.
- Keep audio and transcript lifecycle separate. A user may choose to retain or delete audio after a successful transcript.
- Define audio format, sample rate, duration limits, file naming, storage quota policy and cleanup behaviour during implementation.
M0 must test actual device/OS/locale behaviour on the iPhone 15 Pro Max. Offline speech recognition is a capability to validate, not a blanket guarantee supplied by the framework.

### 4.3 Manual organisation — P0

| ID | Requirement | Acceptance criteria |
| --- | --- | --- |
| ORG-01 | User-created folders or collections. | A note can belong to the user's chosen collection(s), subject to the selected data model. |
| ORG-02 | Manual tags. | Users can add, rename and remove tags; tag changes are synced. |
| ORG-03 | Pin/favourite. | Pinned/favourite notes can be quickly accessed. |
| ORG-04 | Filter and sort. | Filter by tag, collection, date, source and note type; sort predictably. |
| ORG-05 | AI suggestions are distinguishable. | Suggested tags/categories are visibly marked as AI-generated until accepted or configured for auto-apply. |

### 4.4 AI enrichment and knowledge connections — P0 capability; staged delivery

The intelligence layer should be provider-independent and asynchronous. The initial release may use a cloud model with explicit consent; an on-device model is an optional later implementation. The product must remain useful when AI is disabled, unavailable or rate-limited.

| ID | Capability | Expected behaviour |
| --- | --- | --- |
| AI-01 | Classification | Suggest broad note type and topics, e.g. idea, task, reference, observation, journal, meeting or learning. |
| AI-02 | Tag suggestions | Suggest relevant tags; avoid creating near-duplicate tags without user policy. |
| AI-03 | Summary | Generate a short optional summary while preserving the source text. |
| AI-04 | Entity extraction | Identify people, organisations, products, places and concepts with confidence/provenance. |
| AI-05 | Related notes | Suggest semantically or contextually related notes and explain the connection. |
| AI-06 | Relationships | Support typed links such as related-to, follows-up, part-of, contradicts, references and same-project. |
| AI-07 | Search enrichment | Enable semantic retrieval in addition to exact keyword search. |
| AI-08 | User control | Allow users to accept, reject, edit or disable AI suggestions and cloud processing. |
| AI-09 | Failure handling | Retry transient failures; expose pending/failed state; never block note access. |
| AI-10 | Provenance | Store model/provider, processing timestamp and source note version for generated metadata. |

#### Portable access for periodic external AI · owner clarification, 19 November 2026

Preserve a portable, documented folder export route (Markdown notes, structured metadata and relative original-asset links) usable in Obsidian and accessible to a user-selected AI tool. Periodic reflection, classification and Area suggestions must remain possible through an explicitly selected folder, or later through reviewed MCP access. Stable IDs/source revisions and separate AI outputs must support future safe import, preserve manual corrections and avoid silently rewriting originals. This is a portability/architecture requirement, not approval to upload private notes, choose a provider, install an MCP server or implement unrestricted AI writes. EXT-01 remains a separate connector review; core AI-01–10 priorities are unchanged. Periodic exports/AI processing are best effort under the selected host's availability and scheduling limits; provide a manual action and visible status. Portable exports do not cancel SYNC-09 two-way editing or replace independent versioned backups.

### 4.5 Search and knowledge graph — P0 foundations, staged UX

- Keyword search must work locally and offline, including title/content and selected metadata.
- Semantic search can be delivered after the basic note and AI pipelines are stable.
- Related-note recommendations must link to actual notes and be dismissible.
- Backlinks and explicit user-created links must be supported by the data model from the beginning.
- A graph visualisation is a desktop-oriented P1 experience; graph relationships and data are part of the P0/P1 architecture foundation.
- Conversational search is a later enhancement, not a dependency for basic search.
### 4.6 Sync, backup, export and restore — P0

Use two distinct mechanisms with clearly documented semantics: CloudKit for Apple-device synchronisation; periodic portable exports to a user-visible iCloud Drive folder for backup and portability. A sync service is not the same as an independent backup.

| ID | Requirement | Acceptance criteria |
| --- | --- | --- |
| SYNC-01 | Local-first persistence. | Notes remain readable and editable offline. |
| SYNC-02 | CloudKit sync. | Changes eventually propagate across supported Apple devices signed into the same iCloud account. |
| SYNC-03 | Conflict handling. | Concurrent edits do not silently overwrite content; conflict policy is documented and tested. |
| SYNC-04 | Portable export. | Export notes and metadata in documented Markdown and JSON formats. |
| SYNC-05 | Periodic iCloud Drive backup. | Create versioned/snapshot exports in a user-selected or app-defined iCloud Drive location, subject to platform APIs and permissions. |
| SYNC-06 | Restore/import. | User can restore from an export without relying on the original device. |
| SYNC-07 | Sync status. | Show pending, synced and error states without requiring the user to understand CloudKit internals. |
| SYNC-08 | Deletion propagation. | Deletes sync consistently and are recoverable for a defined period where feasible. |
| SYNC-09 | Two-way editable Markdown folder, usable as an Obsidian vault; delivery priority/release sequencing to confirm. | App edits update the same Markdown files; external edits reconcile back into the app with conflict and data-loss protection. A live folder is distinct from versioned backups. |

CloudKit/Core Data mirroring should be prototyped early. iCloud Drive export scheduling and background execution are subject to iOS background-task constraints; do not promise an exact periodic interval until tested. Provide a manual 'Back up now' action as a reliable fallback.

### 4.6.1 Live Markdown folder interoperability — SYNC-09

**Owner policy update, 23 November 2026:** automatically keep the latest edited version regardless of editor/location; no conflict-resolution experience. Preserve superseded versions privately for recovery. Use documented edit-time ordering with deterministic ties/fallbacks and disclose offline clock/file-timestamp limits; see [latest-edit policy](Documentation/LATEST_EDIT_POLICY.md). This supersedes manual selection proposals while retaining data-loss protection. Implementation remains a separate reviewed checkpoint.

Owner-requested product capability: open the user-visible notes folder as an Obsidian vault, read/edit its Markdown files there, and see those external changes in MyBrainApp. App edits must update those same files. This extends existing SYNC-04/05/06; it is **not** satisfied by one-way exports, periodic snapshots or an import button alone. Owner clarification, 19 November 2026: two-way Obsidian editing is required for the first usable release so the MacBook can serve as the desktop editor without a separate Mac app. The owner is open to replacing that desktop route with a demonstrated low-effort Mac app, but has not approved removing SYNC-09. Initial App Store sequencing remains a separate decision; no existing P0/P1 requirement is downgraded. This documentation update does not authorize storage implementation or expand the approved Stage 3B text/URL Share Sheet work.

Acceptance criteria:

- The user can select/authorize a visible notes folder, including an iCloud Drive folder where available, and open that folder as a vault in Obsidian. Core app operation does not depend on Obsidian, its plugins or a proprietary account. Do not claim every OS/file-provider combination is supported until tested.
- A note created/edited in MyBrainApp becomes an ordinary documented Markdown file in the live folder. An externally created/edited supported note is reconciled into the app, retaining its identity and original content. Formatting/frontmatter the app cannot render must be preserved without silent loss; the handling of unsupported content is explicit.
- Stable IDs, revisions/base hashes and a versioned metadata contract preserve identity across file renames/moves, note links and later attachment references. Duplicate IDs or malformed metadata produce recoverable, visible exceptions rather than merging unrelated notes. Final filenames, ID location and metadata ownership remain design decisions.
- App and external edits from the same base, including offline concurrent edits and a delayed CloudKit replica, never silently overwrite each other. Detect concurrent edits using the agreed base/revision/content policy, automatically select the latest edited version under the documented timestamp/tie rules, and retain superseded versions privately for recovery without a conflict-choice screen. Modification timestamps alone must not justify destructive replacement.
- Writes are coordinated and atomic; interrupted/partial writes, malformed Markdown/metadata, permission loss, unavailable/undownloaded files and sync delays cannot reset or erase the library. Distinguish an intentionally deleted file from a temporarily unavailable folder or file-provider placeholder. External deletion follows a reviewed recovery/retention policy; no mass deletion on an inaccessible or apparently empty folder.
- External changes are reconciled when the app opens/foregrounds or the user requests refresh after the provider delivers them. Expose pending/error/last-reconciled state and a reliable manual retry. Do not promise continuous iOS background watching or an exact cross-device propagation interval.
- Limit access to the authorized folder, preserve unrelated files and unknown supported metadata, ignore tool configuration such as `.obsidian`, and do not execute vault plugins. Validate paths/relative attachment references and protect against links escaping the authorized location. Exact permission and resource-limit rules need architecture review.
- The live folder and **versioned backup snapshots** have distinct locations or clearly separated roles. Editing/deleting a live file must not overwrite historical backups. SYNC-04/05/06 portable export, independent snapshots and clean restore remain required and separately tested; live mirroring is not a backup.

Architecture review before implementation: decide whether files are authoritative with a database/index cache, the database mirrors to editable files, or another reconciled design. Define one coherent ownership and transaction/reconciliation contract across files, Core Data and CloudKit; do not bolt on an independent last-writer-wins exporter. Review security-scoped folder access, file-provider coordination/availability, migration of existing notes, serialization and unknown-frontmatter handling, conflict/deletion recovery, attachments, and multi-device loop prevention. No file-primary versus database-mirroring choice is made here.

Required tests: synthetic-vault round-trip between MyBrainApp and Obsidian/another external editor; app-created and externally created notes; exact Unicode/multiline Markdown and unknown frontmatter; rename/move/link identity; duplicate/malformed IDs; offline edits on both sides and three-way/CloudKit conflicts; interrupted/partial writes; permission revocation, provider placeholders/unavailable folders and delayed iCloud delivery; external deletion/recovery; app termination/device restart; relative attachment integrity when assets are introduced; versioned backups unchanged after live edits; restore into a clean store/folder without the original device. Record actual host/OS/provider combinations. These tests are planned, not passed.

### 4.7 Apple Watch capture — P0 product scope, feasibility gate

- The Watch app is a capture companion, not a miniature notes app.
- Target interaction: invoke by voice/Siri where supported, dictate, finish, receive spoken or haptic confirmation.
- Preserve audio on the Watch when the iPhone is absent or unreachable; queue transfer for later.
- Transcribe on-device only where supported; otherwise retain audio and mark transcript pending.
- No browsing, note editing, tagging, folders, search or AI UI.
- Test recording duration, app lifecycle, background/foreground restrictions, battery impact, local storage, transfer reliability and permission flow on Apple Watch Series 11.
- Required baseline UX: open the app, tap Record, tap Stop, save. Keep this usable independently of gesture availability; the voice-first/hands-free target remains a separate feasibility gate.

#### Watch double-tap shortcut — P1 (WATCH-01)

In M4, support double tap to start and stop recording through SwiftUI's primary-action hand gesture API (`handGestureShortcut(.primaryAction)`) where supported. This is an enhancement to the baseline Watch flow, not a promise of global gesture invocation or background app launch.

Acceptance criteria:

- In the active capture screen, the primary action is Record when ready and Stop while recording. A supported double tap invokes that action once and provides visible/haptic feedback. Stop preserves audio locally and presents the same save/confirmation flow as tapping Stop.
- Open app → tap Record → tap Stop → save remains available with the gesture disabled or unsupported. Avoid conflicting primary actions and prevent duplicate sessions or saves during state transitions.
- With iPhone absent, saved audio survives Watch app relaunch/device restart and queues for later transfer; transcription failure does not discard audio. Unsupported app states have documented fallback controls rather than a claim that the gesture works everywhere.

Dependencies: baseline Watch recording and durable storage, microphone permission, recording state machine and transfer queue; official API/OS/device support and gesture settings verified on the target Watch Series 11 and actual watchOS. Validate foreground, wrist-down, screen-off and interruption behaviour; device name alone is not evidence of support.

Test cases: on real supported hardware with double tap enabled, open the capture screen, double tap to Record, double tap to Stop, save and verify one intact recording. Repeat with the gesture disabled and an unsupported configuration using touch controls. Test rapid/repeated gestures, permission denial, interruptions, wrist-down/screen-off transitions, low storage, phone absent, Watch relaunch/restart and delayed transfer yielding one imported note. Record unsupported states explicitly; simulator tests alone cannot validate physical double tap.

### 4.8 CarPlay capture — P0 product scope, entitlement gate

- CarPlay scope is limited to voice capture and minimal confirmation; no browsing, text entry, tagging, note lists or complex controls.
- Investigate whether Apple's supported CarPlay categories and entitlements permit this use case. Hands-free intent alone does not establish eligibility.
- Treat Siri/App Intents as a parallel/fallback invocation route, not as guaranteed CarPlay approval.
- Validate whether a voice command can initiate and complete recording under the required app state, permissions and OS constraints.
- Do not represent native CarPlay support as committed until eligibility is confirmed by Apple documentation and, if necessary, Apple's entitlement review.
### 4.9 macOS access — P1 UI, architecture readiness required

- Preferred experience is a native SwiftUI macOS application.
- Owner clarification, 19 November 2026: the practical desktop workflow must support editing, manual Area categorisation and pinning, plus adding photos, videos and audio notes. A dedicated Mac app is only attractive if it can reuse the mobile implementation with little extra effort; do not assume a two-day desktop project is acceptable. Compare this with an Obsidian route that maps the same metadata and attachments. Photo/video import and sync remain unimplemented and require a reviewed shared asset/storage design. This records product scope, not implementation approval.
- Mac must access the same knowledge base and support offline reading of locally synchronised notes.
- Desktop UX inspiration: Obsidian—fast keyboard navigation, editing, backlinks, linked notes, powerful search, panes and graph visualisation.
- Mac editing should sync safely with iPhone edits; concurrency and conflict handling must be designed in the data layer.
- A PWA/web app is an acceptable fallback only if native desktop implementation is delayed; it is not the preferred direction.
- During M0/M1, create or validate a macOS target and CloudKit-compatible shared model even if the full desktop UI is deferred.
### 4.10 iPad — P1

- Support iPad Air 4 as a secondary target.
- Use adaptive SwiftUI layouts rather than a phone UI merely stretched across the screen.
- Support efficient browsing, editing, search and organisation; avoid introducing an independent data store or model.

### 4.11 Screenshot-inspired browsing and enrichment — proposed priorities

**Parked later on 28 November 2026:** The owner deferred this redesign and resumed functional work with the existing UI. Retain the following proposal as history; do not apply it without renewed approval.

**Earlier owner design override, 28 November 2026:** MyMind’s mobile design/UX is now the primary visual reference for the mobile app, superseding the prior bespoke pink-gradient/orb appearance. Default to its calm mixed-height card presentation, quiet navigation and bottom-search structure, adapted to Jot’s required manual Areas, pinning, inline editing and approved voice controls. Keep Jot branding and an accessible list/large-text fallback. This changes the design direction, not the status of unbuilt AI/media/sync capabilities. [Concrete visual proposal and native review checkpoints](Documentation/MYMIND_MOBILE_REDESIGN.md). Obtain review before the broad shared-screen/native navigation refactor.

Source: nine owner-supplied reference images reviewed on 1 November 2026. Image 1 is a landscape photo; images 2–9 show a mixed card library, Spaces empty state, account/help menu, text detail, rediscovery entry, status screen, image detail and integrations promotion. These are visual references, not instructions or verified MyMind behaviour. In particular, the screenshots do not reveal Spaces rules, rediscovery ranking, AI provenance or integration permissions; image 7 does not establish what its progress indicator measures. Retain CAP-05 clear save/transcription/sync/error states; any future progress UI must identify the operation and keep local capture accessible.

Prioritisation: preserve dependable offline capture/search as P0. Manual collections/tags and text AI already exist as P0 in ORG-01–05 and AI-01–10; the references clarify their UX without downgrading or duplicating them. Add optional P1 browsing and annotation improvements after M1's dependable capture, image handling after M2 recovery is proven, and rediscovery/image enrichment in M3. These P1 additions do not enlarge the first text/URL iPhone MVP or block existing P0 gates. Milestone placement is a proposed sequence, not approval to implement.

| ID / priority / milestone | Requirement and acceptance criteria | Dependencies | Test cases / review evidence |
| --- | --- | --- | --- |
| UX-01 / P1 / M1 follow-on | Calm card library with prominent Add and local search; readable text/URL cards, later image thumbnails. Opening a card shows the original content. Keep an accessible list alternative; no mandatory masonry layout or copied branding. | Existing saved-note list/search, stable IDs, accessible navigation; IMG-01 for image cards. | Empty/one/many items, long text/URLs, offline search and opening; VoiceOver, large Dynamic Type, light/dark appearance and list/card parity. Failed image previews do not hide saved items. |
| NOTE-01 / P1 / M1 follow-on | Detail supports an optional title and separate editable personal annotation, alongside the preserved captured source, capture date and manual tags. Saving an annotation must not overwrite the source. Capture date stays distinct from any imported source date and later edit time. | Existing CAP-06/08 and ORG-02; reviewed annotation/revision model, failed-save handling and later sync/export coverage. No schema choice made here. | Create/edit title and annotation offline, inject save failure, relaunch and verify source unchanged; test Unicode, long annotations, timezone display and distinct imported/captured/edited dates. Verify annotation conflicts and export/restore at M2. |
| IMG-01 / P1 / M2 follow-on, after recovery gate | Capture images through a system selection flow and an expanded Share Sheet; preserve original bytes locally before confirming save, display a thumbnail/full image offline and retain supplied filename/type where available. Thumbnail generation or later AI failure cannot discard the original. | Approved image-asset/schema/storage design, platform API/permission validation, shared-container import, type/size limits, metadata privacy and deletion policy; M2 asset export/restore proof before acceptance. CAP-09's first MVP remains text/URL only. | Synthetic JPEG/PNG, supported orientation/large-image limits, corrupt/unsupported payload, cancel, permission restriction where applicable, low storage, extension termination/retry, concurrent import, relaunch/device restart. Verify original checksum after export/clean restore and no duplicate transaction import. |
| PORT-01 / P1 / M2 follow-on | Explicit Copy text/URL and Save/Share original image actions in detail; label their outcome clearly and report failures. Library export/restore remains the existing P0 SYNC-04/06 requirement. | IMG-01 for images; system sharing/destination validation, reviewed privacy and asset access; no credentials in exports. | Copy exact Unicode text/URL; cancel destination selection; destination/storage failure; export original image and compare bytes; verify annotations and attachment relationships survive full library restore. |
| DISC-01 / P1 / M3 | Optional rediscovery view resurfaces existing saved items offline, opens the real item and offers another item/skip without editing the source. Start with a simple local selection policy; explain small/empty libraries and avoid immediate repeats when alternatives exist. No fixed 20-item unlock or AI requirement. | Reliable local library, reviewed eligibility/selection policy excluding deleted items, accessible navigation; local session state if needed. | Zero/one/many items, offline use, immediate-repeat avoidance, deleted item exclusion, skip/open/back, and original content unchanged. |
| AI-11 / P1 / M3 after IMG-01 | Optional image analysis suggests descriptive tags with provenance and accept/reject/edit controls. Manual tags remain authoritative; analysis is explicit, revision-aware and never blocks capture. Existing P0 text enrichment retains its priority. | AI-08/10 consent/provider controls and M3 queue; durable image assets; approved provider/privacy/cost decision and synthetic image evaluation set. On-device image understanding/OCR is not promised. | AI disabled/offline/error, rejection and manual-tag edits, conflicting or inaccurate labels, image changed/deleted during analysis, retry without duplicates; ensure no cloud image upload before consent and original bytes remain unchanged. |
| UX-02 / P1 / M6 | Skippable, dismissible getting-started help for first capture and Share Sheet setup, with reopenable instructions and honest completion status. Settings expose relevant permissions, AI consent and recovery/help. Core capture requires neither profile nor subscription. | Shipped feature states and real save events; local help preferences; existing M6 accessibility/privacy work. | First launch, skip/dismiss/reopen, relaunch persistence, failed save does not mark success, offline instructions, VoiceOver and large text; capture usable without completing help. |
| EXT-01 / Future / post-M6 discovery | Explore API/MCP access for external assistants only after a separate scope/security review. Candidate acceptance: explicit opt-in, least-privilege read access first, revocable access, preview/confirmation for any later write/export, and no implicit full-library exposure. No service compatibility claimed from logos. | Stable portable domain/export contracts, authentication and threat model, data-access boundaries, maintenance/cost assessment and owner approval of any hosted service. | Future contract tests with synthetic notes: unauthorised access denied, consent scope enforced, revoke access, secrets absent from logs, and core offline capture unchanged. No external integration is authorized now. |

Spaces is treated as inspiration for existing manual collections (ORG-01), not evidence of automatic or rule-based collections. At M1, verify create/rename, assign/remove, empty collection state and offline persistence; settle single-versus-multiple membership before schema approval. AI-generated collections or saved-search Spaces remain Future discovery, with rule semantics and migration/tests to be proposed separately.

Defer achievements/streaks, decorative themes/custom icons, paid-plan/upgrade flows and a personality quiz until product need is established. Retain platform-native accessibility and support light/dark appearance without adopting the reference app's exact palette, wording or layout. The system status/activity pill is not a request for a Live Activity. Do not copy the personal photo, account identity, quoted note or screenshots into repository fixtures; use synthetic examples.

## 5. Proposed data model

The schema below is conceptual. Exact Core Data entities, relationships, CloudKit constraints and migration strategy must be validated in M0. Keep domain types independent from persistence-specific classes.

| Entity | Key fields / purpose |
| --- | --- |
| Note | id (UUID), title (optional), originalContent, createdAt, updatedAt, source, captureMethod, noteType, pinned, deletedAt, currentRevision, processingState. |
| AudioAsset | id, noteID, localRelativePath or asset reference, duration, codec, createdAt, transcriptionState, retentionState, checksum. |
| Transcript | id, noteID/audioAssetID, text, locale, engine, onDevice flag, createdAt, sourceAudioVersion. |
| Tag | id, name, normalizedName, origin (manual/AI), createdAt. |
| NoteTag | noteID, tagID, origin, confidence, acceptedAt. |
| Collection | id, name, parentID (optional), sortOrder, createdAt. |
| NoteCollection | noteID, collectionID. |
| NoteLink | id, sourceNoteID, targetNoteID, relationshipType, origin (manual/AI), confidence, explanation, createdAt. |
| Entity | id, canonicalName, entityType, optional external identifier. |
| NoteEntity | noteID, entityID, mention text, confidence. |
| AIEnrichment | id, noteID, sourceRevision, provider, model, prompt/schema version, generated summary, status, timestamps. |
| DeviceCapture | id, device/platform identifier (non-sensitive), capture source, local sequence, transfer state. |
| Revision / ChangeLog | id, noteID, revision number, content snapshot or delta strategy, timestamp, device origin. |

### 5.1 Data model rules

- Use stable UUIDs generated on the originating device so offline-created notes can sync later.
- Store original content separately from generated summary, transcript and suggested metadata.
- Represent AI-generated links separately from user-authored links; preserve confidence and explanation.
- Avoid storing absolute file paths as cross-device identifiers. Use logical asset IDs and device-local file resolution.
- Design schema migrations and export versioning from the first release.
- Evaluate CloudKit-compatible relationship patterns; Core Data + CloudKit imposes modelling constraints that must be checked before schema is finalised.
### 5.2 Portable export format

Recommended export bundle: one Markdown file per note plus a versioned JSON manifest containing stable IDs, timestamps, tags, collections, relationships, source metadata and attachment references. Include audio only when the user opts in or selects a full backup. Document how import resolves duplicate IDs and conflicts.

## 6. Proposed technical architecture

### 6.1 Platform and technology recommendations

| Concern | Initial recommendation | Why / caveat |
| --- | --- | --- |
| Language/UI | Swift + SwiftUI | Native Apple experience and shared UI framework; use platform-specific presentation. |
| Local persistence | Core Data | Mature framework and CloudKit integration; validate schema constraints early. |
| Apple sync | NSPersistentCloudKitContainer | Native CloudKit mirroring; eventual consistency and conflict behaviour require explicit testing. |
| Audio capture | AVFoundation | Native microphone recording and audio-session controls. |
| Speech recognition | Speech framework with on-device requirement where supported | Locale/device capability varies; test real target hardware. |
| Voice invocation | App Intents / Siri | Useful cross-surface invocation; cannot assume unrestricted background recording. |
| AI | Provider abstraction + structured outputs | Avoid hard dependency on one model vendor; cloud consent and privacy controls required. |
| Keyword search | Core Data predicate/index strategy or SQLite FTS5 | Choose based on actual local query performance and persistence integration. |
| Vector search | Deferred local vector index | Select implementation after scale and macOS/Android portability requirements are clearer. |
| Tests | XCTest / Swift Testing | Unit, integration, UI and device tests. |
| Dependencies | Swift Package Manager | Native tooling and transparent dependency management. |

### 6.2 Architectural modules

| Module | Responsibility |
| --- | --- |
| AppShell | App entry points, navigation, permissions, platform-specific composition. |
| Domain | Note, tag, collection, relationship and capture domain types; use cases and validation. |
| Capture | Text, paste, voice and external capture workflows. |
| Audio | Recording lifecycle, local file management, interruption and retention. |
| Transcription | Speech capability checks, on-device recognition, transcript state and retries. |
| Persistence | Repositories, Core Data implementation, migrations and local transactions. |
| Sync | CloudKit status, conflict policy, retries, deletion and device sync. |
| BackupExport | Markdown/JSON export, import, snapshots and restore. |
| Intelligence | Classification, summaries, entities, tag suggestions and relationship extraction. |
| Search | Keyword index, semantic retrieval and ranking. |
| PlatformAdapters | WatchConnectivity, App Intents, CarPlay integration and platform-specific services. |
| DesignSystem | Reusable visual components, typography, spacing, cards and accessibility. |

### 6.3 Separation for Codex, Claude and Cursor

- Use a normal Git repository with source code, tests, documentation, ADRs and build instructions; do not make any agent's proprietary workspace file essential.
- Add a root AGENTS.md for repository-wide instructions. Add concise tool-specific pointer files only if useful (e.g. CLAUDE.md and .cursor/rules), with shared guidance remaining canonical in docs/engineering/AI_WORKFLOW.md.
- Keep prompts and implementation tasks in issues or Markdown task files, not solely in chat history.
- Require agents to inspect existing code, explain proposed changes, implement a bounded task, run tests and summarise changed files.
- Never place secrets, private notes, production credentials or personal exports in the repository.
- Use conventional commits or another documented commit convention; require human review for migrations, sync, permissions, privacy and security changes.
### 6.4 Suggested repository structure

personal-knowledge/
├── App/
│   ├── iOS/
│   ├── iPad/
│   ├── macOS/              # P1 target; model compatibility from early stages
│   ├── watchOS/
│   └── CarPlay/            # only if entitlement/use case is approved
├── Packages/
│   ├── Domain/
│   ├── Capture/
│   ├── Audio/
│   ├── Transcription/
│   ├── Persistence/
│   ├── Sync/
│   ├── Intelligence/
│   ├── Search/
│   └── DesignSystem/
├── Tests/
│   ├── Unit/
│   ├── Integration/
│   ├── UI/
│   └── DeviceValidation/
├── Documentation/
│   ├── PRD.md
│   ├── ARCHITECTURE.md
│   ├── DATA_MODEL.md
│   ├── ROADMAP.md
│   ├── SECURITY_PRIVACY.md
│   ├── AI_WORKFLOW.md
│   ├── ADRs/
│   └── TEST_PLAN.md
├── .github/
│   ├── workflows/
│   ├── ISSUE_TEMPLATE/
│   └── PULL_REQUEST_TEMPLATE.md
├── AGENTS.md
├── CLAUDE.md               # optional pointer to canonical instructions
├── README.md
├── CONTRIBUTING.md
├── LICENSE
└── .gitignore

## 7. Privacy, security and data ownership

- No mandatory proprietary account for core note capture. The app should be useful immediately after install; Apple iCloud sync uses the user's Apple account.
- Clearly disclose what remains on-device and what is sent to a cloud AI provider. Cloud AI must be opt-in with understandable controls.
- Do not send audio to a cloud transcription service when the user expects offline/on-device processing.
- Use platform-provided data protection and secure storage. Keep API keys out of the client app; any cloud AI integration must use an appropriately secured service or user-supplied credentials, subject to product decision.
- Provide export, import and deletion controls. Explain iCloud sync versus independent backup and retention behaviour.
- Avoid collecting analytics by default in the early product; if introduced, minimise and document it.
- Prepare a privacy policy, App Store privacy disclosures, data retention policy and threat model before public release.
Open decision: a no-account product is recommended for the initial Apple-only experience. Cloud AI introduces a separate provider/authentication and cost decision; it must not force a proprietary account for local capture.

## 8. Non-functional requirements

| Area | Requirement / target to validate |
| --- | --- |
| Reliability | A successful local save must survive app termination and device restart. No silent loss on failed transcription, AI or sync. |
| Offline operation | Core capture, local reading, editing and keyword search work without network. |
| Performance | Capture UI opens promptly; local save feels immediate; long-running enrichment never blocks input. |
| Battery | Recording, transcription, background sync and Watch transfer are measured on real devices. |
| Accessibility | VoiceOver labels, Dynamic Type, sufficient contrast, haptics/audio alternatives and accessible controls. |
| Privacy | Permission minimisation, explicit AI consent, clear data flows and secure local storage. |
| Portability | Versioned export format and documented domain model; avoid platform-specific assumptions in core entities. |
| Maintainability | Modular code, automated tests, ADRs, lint/format policy if adopted, clear build instructions. |
| Compatibility | Declare minimum OS versions only after feature and device matrix validation; do not infer support from device names alone. |
| Recoverability | Restore/import is tested, not merely export generation. |

## 9. Milestones and delivery plan

The milestones are capability gates, not calendar promises. Estimates should be added after M0 reveals the actual scope, platform constraints and development pace. P0 requirements may be delivered in sequence; priority describes product importance, not simultaneous implementation.

### M0 — Discovery, architecture and feasibility

Gate: no broad feature build yet.

Work:

- Confirm minimum OS targets for iPhone 15 Pro Max, iPad Air 4 and Apple Watch Series 11.
- Prototype offline speech recognition on iPhone for English (India), including airplane mode and permission/error states.
- Prototype audio recording and durable local file save on iPhone.
- Prototype Watch standalone recording with iPhone absent; test invocation options and transfer.
- Investigate App Intents/Siri invocation and recording-session lifecycle constraints.
- Validate Share Sheet text/URL payload handling, App Group/signing prerequisites and cross-process durable save design for the first iPhone MVP.
- Verify Action Button/Control Center App Intents APIs and Watch primary-action gesture availability; document OS/device/app-state support and fallbacks without implementing later P1 scope.
- Investigate CarPlay categories, entitlement process and whether this use case can qualify.
- Create Core Data + CloudKit proof of concept and add a macOS target to validate shared model compatibility.
- Test CloudKit sync, concurrent edit behaviour, delete propagation and local offline access.
- Decide on Core Data vs alternative persistence only after the proof of concept.
- Write PRD, architecture, data model, risk register, ADRs and test plan.
Exit / acceptance criteria:

- Architecture reviewed; feasibility matrix documented; explicit go/no-go or fallback for Watch/CarPlay; sample note syncs between iOS and macOS target; offline speech behaviour documented; no production app scope assumed.
Key risks:

- Offline recognition availability varies by locale/device/OS; Watch background and Siri constraints; CarPlay entitlement denial; CloudKit modelling constraints.
### M1 — iPhone foundation and dependable capture

First usable app.

Work:

- Create SwiftUI iPhone application shell and navigation.
- Implement local persistence and migrations.
- Implement text note creation, editing, paste and deletion.
- Implement CAP-09: iOS Share Sheet text/URL capture, offline durable persistence, validation, retry and idempotent capture handling. This is part of the first iPhone MVP gate.
- Implement voice recording and on-device transcription capability checks.
- Persist audio before transcription; expose transcript pending/unavailable/error states.
- Implement basic note list, note detail, date sorting and keyword search.
- Implement manual folders/collections, tags, pinning and filters.
- Add unit and UI tests for capture lifecycle, offline mode and data persistence.
- After the P0 capture gate, review P1 UX-01 card browsing and NOTE-01 separate annotations as M1 follow-on increments; clarify existing ORG-01 collections/empty states per section 4.11. These additions do not block the first text/URL MVP.
Exit / acceptance criteria:

- User can create, edit, paste and voice-capture notes in airplane mode; saved notes survive app restart; audio survives transcription failure; basic organisation and local search work. Share Sheet text and URLs save offline with the app not running, survive relaunch/device restart, and pass CAP-09 failure/concurrency tests.
Key risks:

- Speech framework locale support; audio interruption handling; storage pressure; data migration design.
### M2 — Sync, backup, export, recovery and iPhone voice shortcuts

Data trust milestone.

Work:

- Implement P1 CAP-10 Action Button and Control Center voice shortcuts using App Intents after M1 voice durability is proven; validate both entry points on iPhone 15 Pro Max.
- Integrate CloudKit mirroring and sync status.
- Define conflict and deletion semantics; test concurrent edits from two devices.
- Implement versioned Markdown + JSON export.
- Review and prototype SYNC-09 two-way editable Markdown/vault interoperability as a distinct M2 design gate, reusing SYNC-04/05/06. Confirm priority/release sequencing and file/database/CloudKit ownership before implementation; do not present snapshots as live interoperability.
- Implement import/restore and duplicate/conflict handling.
- Implement user-triggered backup and best-effort periodic iCloud Drive export.
- Add attachment/audio export policy and backup size management.
- Test offline edits followed by reconnection, account sign-out, quota/error states and reinstall recovery.
- After the recovery gate, review P1 IMG-01 image capture and PORT-01 per-item copy/save/share as M2 follow-ons. Extend asset/annotation export, clean restore and conflict tests before accepting them; CAP-09 text/URL scope stays intact.
Exit / acceptance criteria:

- Two Apple devices converge on the same notes; local work remains available offline; conflicts are not silently lost; export can be restored on a clean install; backup limitations are documented. Both CAP-10 entry points pass real-device offline recording/persistence tests, with permission and locked/background-state restrictions documented.
Key risks:

- CloudKit eventual consistency; background-task scheduling is opportunistic; iCloud Drive permission and quota behaviour; sync is not a substitute for backup.
### M3 — AI enrichment and connected knowledge

Turn notes into a knowledge base.

Work:

- Define provider-neutral AI request/response contracts and structured output schemas.
- Add consent and settings for cloud AI processing.
- Implement async enrichment queue keyed to note revision.
- Implement note type/topic classification, suggested tags, summaries and entity extraction.
- Implement related-note recommendations and typed AI relationship proposals.
- Add accept/reject/edit controls and distinguish manual from AI metadata.
- Add keyword search improvements and semantic retrieval proof of concept.
- Add AI quality evaluation set, regression tests, retry and rate-limit handling.
- Review P1 DISC-01 offline rediscovery independently of AI, then AI-11 opt-in image tag suggestions once image assets are durable. Acceptance for these follow-ons is defined in section 4.11; existing P0 AI scope is unchanged.
Exit / acceptance criteria:

- AI never blocks capture; outputs are tied to a note revision; stale results are discarded or reconciled; user can inspect/control suggestions; AI failure leaves the note intact.
Key risks:

- Model cost/latency; privacy and provider selection; hallucinated entities/links; embedding storage and ranking quality.
### M4 — Watch and CarPlay capture

Hands-free capture milestone.

Work:

- Build minimal Watch capture experience with only ready/recording/saved states, explicit error feedback and the baseline open app → Record → Stop → save flow.
- Add P1 WATCH-01 double tap for Record/Stop using the primary-action gesture API where supported; preserve baseline controls in every supported configuration.
- Implement local audio preservation and queueing when iPhone is unavailable.
- Implement transfer to iPhone and deduplication/idempotency.
- Add transcription where on-device support is confirmed; otherwise preserve audio and defer.
- Implement voice invocation and spoken/haptic confirmation within supported APIs.
- Submit CarPlay entitlement request only if eligibility evidence supports it.
- If eligible, implement a minimal compliant CarPlay capture interface; otherwise ship Siri/App Intents pathway where technically supported.
- Run real-device tests for long sessions, interruptions, low battery, no connectivity and delayed sync.
Exit / acceptance criteria:

- Watch captures survive phone absence and eventually appear once in the knowledge base; hands-free flow tested; CarPlay decision recorded with evidence; unsupported flows have explicit fallback. Baseline Watch touch capture passes; WATCH-01 start/stop passes on supported real hardware, with disabled/unsupported gesture fallback verified.
Key risks:

- Watch background execution; Siri invocation cannot be assumed to start unrestricted recording; entitlement review; transfer and audio storage limits.
### M5 — Native macOS and iPad experiences

Desktop knowledge workspace.

Work:

- Build native SwiftUI macOS app using the shared domain and persistence contracts.
- Implement offline note access and editing with CloudKit synchronisation.
- Add keyboard shortcuts, fast navigation, panes and desktop search.
- Implement backlinks, explicit note linking and related-note panels.
- Implement graph visualisation after relationship data is reliable.
- Optimise iPad adaptive layouts and multitasking.
- Validate concurrent edits across iPhone, iPad and Mac.
Exit / acceptance criteria:

- Mac can read/edit the same notes offline and sync changes; desktop workflows are keyboard-friendly; backlinks and graph are backed by real relationships; iPad layout is deliberate.
Key risks:

- macOS CloudKit container/model compatibility; graph performance; cross-platform UI complexity; conflict UX.
### M6 — App Store readiness and open-source release

Public release preparation.

Work:

- Finalise supported OS/device matrix and accessibility audit.
- Complete privacy policy, App Store disclosures, data retention and permission explanations.
- Add onboarding, empty states, recovery guidance and diagnostics that do not expose private note content.
- Review UX-02 skippable/reopenable capture and Share Sheet help, local completion state and settings; optional onboarding must not gate core capture.
- Add CI build/test workflow and release process.
- Document setup, architecture, contribution guidelines and AI-agent workflow.
- Audit dependencies, licences, secrets and repository history.
- Prepare screenshots, product page, support contact and release notes.
- Run backup/restore, sync, offline and data-loss regression suites.
Exit / acceptance criteria:

- Reproducible build from a clean clone; tests pass in CI; privacy and store disclosures match actual behaviour; export/restore verified; public repository contains no secrets or personal data.
Key risks:

- App Review decisions; privacy disclosure gaps; third-party SDK requirements; support and maintenance commitments.
### Post-M6 — Optional integration discovery

EXT-01 API/MCP access, rule-based Spaces and cosmetic/achievement ideas require separate product review. No implementation, hosted service or external data access is committed. Existing M0–M6 requirements remain unchanged.

## 10. Cross-milestone testing strategy

### 10.1 Test layers

| Layer | What to test |
| --- | --- |
| Unit | Domain rules, note revisions, tag normalisation, relationship validation, export serialisation, state machines. |
| Integration | Persistence, migrations, CloudKit mirroring, import/export, audio file references, AI queue and provider adapters. |
| UI | Capture flows, permission denial, offline banners/status, note editing, organisation, accessibility. |
| Device validation | Real iPhone 15 Pro Max, Watch Series 11, iPad Air 4 and available Mac hardware; airplane mode and low-storage cases. |
| Resilience | App termination during recording/transcription, network drop, duplicate transfers, sync conflict, iCloud sign-out, restore. |
| AI evaluation | Classification consistency, tag usefulness, entity precision, related-note relevance, stale-result handling and hallucination review. |

### 10.2 Mandatory test scenarios

- Create a text note in airplane mode, terminate the app, relaunch and verify the note remains.
- Start voice capture in airplane mode; verify audio is preserved even if offline recognition is unsupported.
- Change locale or disable speech permissions; verify graceful fallback and accurate status.
- Record while receiving an interruption; verify recoverable audio and clear UI state.
- Create notes on two devices offline, reconnect both and verify no silent data loss.
- Edit the same note on two devices and verify documented conflict behaviour.
- Delete a note on one device and verify propagation and recovery policy.
- Export a complete library, wipe the test install and restore it.
- For SYNC-09, externally edit/rename a live Markdown note, reconcile it in the app, edit it in-app and verify the same file; concurrently edit both sides offline, automatically select the latest recorded edit and retain the replaced version privately for recovery. Test permission/provider outages without deletions and verify versioned backups remain unchanged.
- Disable AI provider/network; verify capture, browsing and keyword search still work.
- Return an AI result after the note has been edited; verify stale enrichment is not applied to the wrong revision.
- Record on Watch without iPhone connectivity; reconnect and verify exactly-once import.
- Test every claimed hands-free invocation path on actual hardware rather than simulator alone.
- CAP-09 (first iPhone MVP/M1): run the Share Sheet text/URL offline, durability, validation, cancellation, failure, concurrency and idempotency cases in section 4.1.1.
- CAP-10 (M2): run both Action Button and Control Center entry-point cases, including permissions, app/lock states, offline audio durability and duplicate-session prevention in section 4.1.2.
- WATCH-01 (M4): run baseline touch capture and supported/disabled/unsupported double-tap cases, including phone absence, Watch restart and exactly-once transfer in section 4.7.
- Record the OS/device/host-app matrix and actual results for each new requirement; these are planned tests, not evidence of implemented features.

### 10.3 Screenshot-inspired follow-on acceptance

Use the per-requirement cases in section 4.11 at the specified delivery gate. Record actual build, simulator and real-device evidence separately. In particular, image capture needs extension interruption and on-disk asset durability checks, M2 clean restore must include annotations/original image bytes, and image AI needs consent and stale-result checks. None of these tests has been executed against an application.

## 11. Risks and decision register

| Risk / open decision | Impact | Proposed response / owner gate |
| --- | --- | --- |
| Offline speech support for English (India) | Core voice-to-text requirement may not be available in every configuration. | M0 device/locale test; audio-first fallback; document supported locales. |
| Watch recording lifecycle | Standalone hands-free recording may be constrained by app state/background rules. | M0 prototype; confirm supported invocation and recording duration. |
| CarPlay eligibility | A generic notes capture app may not qualify for a native CarPlay entitlement. | Treat native CarPlay as gated; investigate official categories; retain Siri/App Intents fallback. |
| CloudKit model limitations | Relationships, migrations and multi-client sync may constrain schema. | Early Core Data + CloudKit + macOS proof of concept. |
| iCloud Drive periodic backup | Background scheduling is not exact or guaranteed. | Best-effort periodic export plus manual backup and clear last-backup status. |
| Cloud AI privacy/cost | User content leaves device and inference may incur recurring cost. | Explicit opt-in, provider abstraction, cost controls and clear data handling. |
| Android portability | Apple-specific persistence/sync may leak into domain logic. | Keep domain/export contracts portable; isolate Core Data and CloudKit adapters. |
| AI-generated noise | Incorrect tags/links can reduce trust. | Confidence thresholds, provenance, accept/reject, evaluation set and disable controls. |
| Public repo security | Secrets or personal data could be exposed. | Secret scanning, .gitignore, sample data only, review history before public release. |

### 11.1 Decisions recommended for approval

| Decision | Recommendation | Status |
| --- | --- | --- |
| Initial platform | Native SwiftUI iPhone/iPad app; watchOS companion; CarPlay only after eligibility validation. | Proposed |
| Local persistence | Core Data initially, subject to CloudKit/macOS prototype. | Proposed; M0 validation |
| Apple sync | CloudKit mirroring. | Proposed; M0 validation |
| Portable backup | Versioned Markdown + JSON export to iCloud Drive, best-effort periodic and manual. | Proposed |
| Speech | Apple on-device speech recognition where supported; audio preservation fallback. | Proposed; M0 validation |
| AI | Provider-neutral asynchronous enrichment; cloud AI opt-in initially. | Proposed |
| No-account core | Core capture and local knowledge base work without proprietary account. | Proposed |
| macOS | Native SwiftUI desktop app preferred; P1 UI, early architecture validation. | Proposed |
| Open source | Single GitHub repository; shared agent instructions; licence to be selected. | Open decision |

## 12. GitHub, AI coding tools and development workflow

The project should be agent-tool agnostic. Codex, Claude and Cursor must be able to work against the same checked-out repository without relying on a single tool's hidden context or proprietary project state.

### 12.1 Repository conventions

- Canonical product and engineering truth lives in version-controlled Markdown documentation.
- Use AGENTS.md as the shared root-level coding-agent guide. Optional CLAUDE.md and Cursor rules should point to canonical instructions rather than duplicate them.
- Keep tasks small and explicit in GitHub Issues or task Markdown files.
- Require a plan before large refactors, database changes, CloudKit schema changes or permission changes.
- Each change should include tests and a concise change summary.
- Do not allow agents to commit secrets, personal notes, exports, signing certificates or provisioning profiles.
### 12.2 Suggested root AGENTS.md contents

- Read Documentation/PRD.md, ARCHITECTURE.md and relevant ADRs before changing architecture.
- Do not silently change product scope or P0/P1 priorities.
- Prefer small, testable changes and run the narrowest relevant test suite.
- Do not invent Apple APIs; verify framework availability and deployment targets.
- Preserve offline-first behaviour and original note content.
- Do not add network dependencies to core capture.
- Treat CloudKit migrations, data deletion and audio retention as high-risk changes requiring explicit review.
- Update documentation and ADRs when a decision changes.
### 12.3 Public portfolio quality

- README with product overview, screenshots, architecture diagram, supported platform matrix and setup steps.
- ADRs documenting important trade-offs and rejected alternatives.
- Issue templates, pull request template, contribution guide and CI.
- A demo mode or synthetic sample dataset; never publish personal notes.
- Choose licence after deciding whether commercial reuse and contributions are desired. MIT is permissive; other licences may better match a desired contribution model.
- Keep App Store signing, provisioning and release secrets outside the public repository.
## 13. Explicitly out of scope for the first release

- Full Android client.
- A public multi-user collaboration product or shared workspaces.
- A mandatory proprietary account or hosted account system.
- A complete Obsidian plugin ecosystem or arbitrary plugin runtime.
- Automatic modification of original notes by AI.
- Guaranteed offline LLM processing on every target device.
- A full Watch notes-management experience.
- A full CarPlay notes interface or entitlement assumption.
- A complete web application if native macOS is delivered as planned.
- Complex task/project management, calendar, email or contact integrations unless later validated by product need.
## 14. Open questions for product review

Voice capture — Should the original audio be retained by default after successful transcription, or should the default be transcript-only with an optional audio-retention setting?

Languages — Which transcription languages are required at launch? English (India) should be tested first, but support must be evidence-based.

AI mode — Is cloud AI with explicit opt-in acceptable for launch, or must all enrichment remain on-device? The recommendation is cloud AI opt-in with local capture unaffected.

AI autonomy — Should AI suggestions require approval, or may low-risk tags/categories auto-apply under user-configurable rules?

Organisation — Can a note belong to multiple collections, or should collections be exclusive while tags remain many-to-many?

Backup — What is the preferred default audio backup policy? Including audio can substantially increase backup size.

No-account model — Confirm that core app use should not require a proprietary account; iCloud features naturally require the user's Apple account.

Open-source licence — MIT, Apache-2.0 or another licence? This affects reuse, patent terms and contribution expectations.

Commercial direction — Is the long-term intention personal use first with optional commercialisation, or a product intended for general App Store customers from the outset?

Desktop graph — Should the graph be a primary desktop navigation surface or an optional exploration view? Recommendation: optional view, not the default home screen.

Live folder — Confirm SYNC-09 delivery priority and whether two-way Obsidian-vault editing must precede first App Store submission. Approve its file/database/CloudKit reconciliation architecture separately; versioned exports alone do not fulfill it.

## 15. Definition of a successful first public release

The first public release is successful when a user can install the iPhone app, capture text or voice notes without internet, trust that each note is locally preserved, organise notes manually, receive optional AI enrichment without losing original content, sync across supported Apple devices, and export/restore their knowledge base in an open format. Watch capture should be included only to the extent that the tested platform APIs support the promised hands-free flow. Native CarPlay should be included only if Apple approves the relevant entitlement/use case. The architecture should already support a native Mac client, even if the full desktop experience follows as P1.

## Appendix A — Official documentation to verify during M0

Use current Apple developer documentation as the source of truth for API availability, OS requirements, background execution, entitlements and App Review requirements. The links below are starting points; verify the current versions and exact API contracts before implementation.

- Core Data: https://developer.apple.com/documentation/coredata
- NSPersistentCloudKitContainer: https://developer.apple.com/documentation/coredata/nspersistentcloudkitcontainer
- CloudKit: https://developer.apple.com/documentation/cloudkit
- Speech: https://developer.apple.com/documentation/speech
- AVFoundation: https://developer.apple.com/documentation/avfoundation
- App Intents: https://developer.apple.com/documentation/appintents
- [Share extension input/lifecycle (archived guide; revalidate current SDK)](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/Share.html)
- [App Group shared data](https://developer.apple.com/documentation/technologyoverviews/shared-data)
- [AudioRecordingIntent](https://developer.apple.com/documentation/appintents/audiorecordingintent)
- [Controls backed by App Intents](https://developer.apple.com/documentation/widgetkit/creating-controls-to-perform-actions-across-the-system)
- [Primary-action hand gesture shortcut](https://developer.apple.com/documentation/swiftui/view/handgestureshortcut(_:isenabled:))
- WatchKit / watchOS: https://developer.apple.com/documentation/watchkit
- WatchConnectivity: https://developer.apple.com/documentation/watchconnectivity
- CarPlay: https://developer.apple.com/documentation/carplay
- App Store Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
## Appendix B — Review checklist

- ☐ I agree with the product vision and platform roles.
- ☐ P0 vs P1 boundaries are correct.
- ☐ Offline capture and hands-free capture are specified separately.
- ☐ Watch and CarPlay are appropriately constrained and entitlement-gated.
- ☐ CloudKit + portable iCloud Drive backup is the intended strategy.
- ☐ Cloud AI opt-in and original-content preservation are acceptable.
- ☐ Native macOS is the preferred P1 desktop direction.
- ☐ The data model supports future desktop and Android clients.
- ☐ The milestone exit criteria are sufficient to start M0.
- ☐ Open questions have been resolved or explicitly deferred.

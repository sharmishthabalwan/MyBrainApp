# Decisions log

The dated record of owner decisions and approved scopes. Newest entries are at the top. `AGENTS.md` holds the standing rules; `Documentation/STATUS.md` holds the current state. Where an older entry conflicts with a newer one, the newer one governs.

## 1 December 2026 · deleting a note is recoverable

Decided by the owner, relayed by the Architect session:

- **Deleting a note is recoverable.** After a confirmation, the note moves to Recently deleted and everything in it is kept: text, title, recordings and their audio files, transcripts, Areas, pin and media. Nothing is removed from disk.
- **Nothing is purged automatically.** There is no timed emptying and no "delete forever" for now; either would change audio-retention behaviour and needs a separate owner decision.
- **Restore puts the note back exactly as it was.**
- Deletion uses the `deletedAt` marker from data model version 7 (pull request 10); there is no separate model change for it.
- This replaces the 30 November answer that allowed a confirmed "Delete permanently", which was never merged.
- Star is not part of this change. A stored star needs a new model version, which the owner has not yet approved.

## 1 December 2026 · first App Store submission

- **The first App Store submission is iPhone, Apple Watch and Siri recording.** The CarPlay screen follows as an update once Apple grants the CarPlay entitlement.
- **The CarPlay entitlement request is sent as soon as the paid developer account exists.**

## 1 December 2026 · recovered recordings

Decided by the owner after a real-iPhone force-quit mid-recording (audio and transcript survived):

- **Recovered recordings save themselves.** When Jot finds a recording cut short because the app was closed, it saves it as a note and transcribes it automatically, exactly like a normal Save; the owner does not want to choose. The new note's text carries a plain, editable line such as "Recording stopped at 0:06 because Jot was closed." No new data-model field. Only cases that are unsafe to save automatically stay in manual review: a conflict with an existing note, a recording with no readable audio, or a save that fails.
- **Recovery and similar messages use a proper notice card:** a title, a short description, one clear button and a close cross, on the same translucent glass as the recording controls. "Recording recovered" offers "Open note"; review cases offer "Review recording". It must not cover the record control.

## 30 November 2026 · recording review and parallel work

After the first round of on-phone checks:

- **Older voice notes are transcribed automatically too**, not only new ones, and the transcript is saved with the note.
- **The interruption message** closes by itself 10 seconds after the call ends, has a close cross on the right, and uses a lighter, more see-through background.
- **The capture bar and recording panel use the glass style** in every state.
- **The note screen gets a bottom row of actions:** Delete, Move (to an area) and Star. Star will later feed Insights AI review and flashcards; that part is future scope. This is its own milestone in a separate session.
- **The owner's phone testing does not block other work.** Independent milestones run in parallel sessions. The owner tests at night and in the morning.

## 30 November 2026 · testing does not gate execution

Decided by the owner in the Architect session, answering "May pull requests merge on my review and your OK, with your phone testing afterwards?" with "Yes, test after merge":

- Pull requests may merge after the Architect session's review and the owner's OK. The owner's phone testing happens afterwards, in their night and morning test slots, and findings become follow-up fixes. Nothing merges without the owner's say-so.
- Milestone briefs must not wait on a merge or on the owner's testing; sessions build on in-flight branches and reconcile later.
- Exception: a change that is one-way on the owner's phone, such as a data-model migration, needs a backup export on the phone before that build is installed.
- Each pull request carries a short owner test script.

## 29 to 30 November 2026 · data model version 7

Agreed by the owner in the Architect session on 29 November; built on branch `claude/cranky-davinci-54a8b5`:

- **One combined, one-way migration to model version 7**, by Core Data's automatic (inferred) migration only. It adds several recordings per note, a media table for photos and videos, a separate text-edit time and a deletion marker. Sync bookkeeping stays outside the database. Watch and CarPlay captures need no new fields.
- **No deletion feature.** The deletion marker only hides notes from reads; adding delete, Recently Deleted or purge is a separate owner decision.
- **Library order uses the latest text edit.** Pinning, finishing a transcription, or adding a recording or media does not reorder notes.
- **The precondition that pull request 6 and the recording rework merge first was withdrawn** (owner: testing on the phone should not block execution work). Version 7 was built on top of pull request 6's branch, which has since merged.

Implementation choices made in this milestone, for owner and Architect review:

- Existing notes get their text-edit time from `updatedAt` in a one-time fill the first time the version 7 app opens the library. Automatic migration cannot copy values, so this is the only step beyond it; it touches only that empty field.
- `updatedAt` now means "last change of anything saved in the note"; `revision` still guards text edits only, so adding a recording does not invalidate an open editor.
- Per-note `schemaVersion`: readers accept 1 to 4. A note is marked 4 only when it holds something only version 7 can store (a second recording or any photo or video). Other notes keep 1, 2 or 3, which still record how they were captured.
- Backups are written as format 2. Format 1 backups (version 6 app) still restore, verified against a real fixture written by the version 6 code. A format 1 backup cannot claim version 7 content.

## 29 November 2026 · first iPhone run

Decided by the owner while testing Jot on a real iPhone for the first time:

- **Jot may download Apple's on-device speech model.** When the model is missing, the note shows a "Download speech model" button; the download starts only when the owner taps it. Transcription itself stays on the phone. This replaces the earlier "no model download" boundary of the transcription pilot. Third-party engines, server transcription and automatic downloads remain unapproved.
- **Voice notes have an "Export recording" action** that hands a copy of the original audio to the iPhone share sheet. The saved original is not moved or changed.
- **Signing uses the owner's free Personal Team.** The team ID is read from `Config/Local.xcconfig`, which is not committed.
- **Recording continues in the background.** The app must no longer stop and save a recording when it leaves the foreground or the phone locks. Real interruptions (calls, microphone loss) still preserve what was captured.
- **Recording controls sit inline,** the way WhatsApp's do, not on a separate screen. Tap to start with no hold or lock; Pause, paused playback, Resume, confirmed Delete; the record control becomes Save.
- **Several recordings per note is parked** as a future feature, with its migration done independently. Merging voice notes into one note is a possible form of it.
- **Automatic transcription is approved, on-device only.** About one minute after a voice note is created, transcribe it in the background and save the transcript in the note, without interfering with use of the app. If it fails or cannot run, it runs the next time the app is in the foreground. It never starts a model download by itself.
- **Recording widget (lock screen and Dynamic Island):** shows a recording indicator, a running counter and a "Stop and save" action; the compact island has no buttons. It uses the same multicoloured gradient as the voice note button, and follows Apple's default island behaviour (tap opens the app, touch and hold expands). Design first, build after the recording rework.

## 29 November 2026 · takeover review and direction

The owner moved development from ChatGPT/Codex to Claude and, after a full review, decided:

- **First published version includes the Apple Watch app and the car (CarPlay) app.** This breadth is the owner's explicit request; do not propose parking it.
- **An Android version of the same app is wanted, and it follows the iPhone version.** It is not part of the first release. Keep the shared folder format stable so Android can read the same notes later.
- **CloudKit is dropped from the roadmap.** The Obsidian folder in iCloud Drive is the Mac route; a second sync channel is not wanted.
- **Get the app onto the real iPhone early.** Device testing comes before further feature breadth on the phone app.
- **Obsidian sync:** keep the database primary, latest edit wins and replaced versions retained. Prove on-device access to the Obsidian iCloud folder with a thin end-to-end test before building further. Prefer "which side changed since the last sync" to decide a winner, and compare edit times only when both sides changed.
- **Integrate prototypes directly** into the main app rather than composing them through overlay scripts.
- **Repository moved out of iCloud** to `~/Developer/Jot`; all work published to GitHub (pull request 3 merged; prototypes on their `codex/*` branches).
- **Working model:** one session per milestone, each ending in its own pull request; implementation mostly on Opus, with planning, briefs and pull-request review coordinated from one chat.
- **Apple Developer account:** the owner has a free Apple ID and will enrol in the paid programme themselves, with guidance. The CarPlay permission request follows enrolment.

## Earlier record · 1 to 28 November 2026

The sections below were moved unchanged from `AGENTS.md` on 29 November 2026. They are history: several boundaries in them (stop-before-next-stage notes, Simulator-only limits, "no delegation") have been overtaken by later entries and by the 29 November decisions above.

### Current boundary

The owner manually reviewed Stage 3A and authorized the editor fixes in `Documentation/EDITOR_REVIEW.md`; these are implemented and verified by three focused Simulator UI tests. The owner explicitly approved `Documentation/STAGE_3B_DESIGN.md`: its local Share Sheet/App Group changes, replay-protection field and V1→V2 migration are implemented and Simulator-tested. The owner accepted the reading/list fixes and authorized Stage 4 on 2 November 2026: offline title/body keyword search and accessibility improvements are now implemented and Simulator-verified in `Documentation/STAGE_4_REVIEW.md`. The owner authorized Stage 5 on 3 November 2026 and chose Simulator checks only: verification is now recorded in `Documentation/STAGE_5_REVIEW.md`: 34 automated scenarios pass, Safari capture/search/relaunch passed direct verification, and one Safari keyboard-focus automation test remains unreliable. Stop for owner review before another feature milestone. Physical-device acceptance remains deferred. Stage 6A was subsequently approved as described below. Signing-team/account changes remain unauthorized. PRD v0.4 SYNC-09 live editable Markdown interoperability is documentation-only; do not choose or implement its storage architecture yet. Apple account/portal changes and paid enrollment are not authorized. Current UI remains revisable. Owner-requested inline link/title-optional reading/list fixes are implemented and recorded in `Documentation/NOTE_VIEW_REVIEW.md`; no storage or permission changes were needed. Image paste remains unsupported; `Documentation/IMAGE_PASTE_PROPOSAL.md` is a separate schema/scope proposal, not authorization. Do not change `work/transcription-comparison` as part of this task. A subsequent milestone requires the owner's authorization; completing one checkpoint does not authorize the next.

### Stage 6A approved scope

On 3 November the owner deferred manual review of earlier stages, requested an upfront explanation before every increment, reviewed `Documentation/STAGE_6_VOICE_PLAN.md` and explicitly replied “start.” This approves 6A local recording, save, playback and recovery, the V3 audio-asset model/migration, microphone purpose/permission flow and retaining saved originals without automatic deletion. This increment is implemented and documented in `Documentation/STAGE_6A_REVIEW.md`: 34 unit/integration checks and nine focused UI journeys pass with generated audio; actual microphone/permission/device validation and one large-text contrast finding remain open. Stop for owner review before 6B. Earlier acceptance and physical-device gates remain pending; Simulator-only and no-install/account-change constraints remain in force. Use synthetic audio for automated tests; clearly distinguish fixture checks from actual microphone and phone tests. Stage 6B transcription and changes to `work/transcription-comparison` remain outside scope. Before each increment explain scope, exclusions, engineering checks and the owner's test steps.

### Stage 6B approved scope and shared-file boundary

The owner read `Documentation/STAGE_6B_ENGINE_REVIEW.md` and approved the Apple-first, installed-assets-only pilot and V4 transcript design. No model download, third-party engine installation, server fallback or new permission is authorized. The owner then instructed: “Let it finish first; continue separate work” while the other chat edits screens/project files. Build and verify separate transcription components without changing those shared files or activating V4 in the live app until that checkpoint is finished. A temporary build/test copy of the merged PR #1 baseline, with a separate Simulator bundle ID and App Group, may validate the components without modifying the live library. This supersedes the earlier statement that all 6B implementation is outside scope; the approved plan and this coordination boundary govern. Do not recommit or merge the other chat's unfinished changes. Actual phone recognition/offline quality remains deferred. Record the foundation results and pending integration in `Documentation/STAGE_6B_FOUNDATION_REVIEW.md`.

The browsing UI checkpoint finished before integration resumed on 12 November. The approved transcription pilot is connected to note detail, the existing writer and search. See `Documentation/STAGE_6B_INTEGRATION_REVIEW.md` for verification and the owner walkthrough. Real-device acceptance remains deferred.

### Stage 7A approved scope

On 13 November the owner authorized the reviewed manual Areas increment in `Documentation/STAGE_7A_AREAS_PLAN.md`. The V5 model imports existing Area definitions and supports multiple manual assignments, Area lists/counts and combined filtering. See `Documentation/STAGE_7A_AREAS_REVIEW.md` for verification. Manual tags and automated filing remain separate checkpoints. Pinning follows the Stage 7B approval below.

### Stage 7B approved scope

On 19 November the owner requested continuation of the reviewed pinning plan in `Documentation/STAGE_7B_PINNING_PLAN.md`. This covers the V6 pin field, saved pin/unpin actions, pinned-first ordering on All and preserving search/filter behavior. Reviews should show real Simulator screenshots of each step with short captions and a brief verification summary. Use disposable content in these captures.

### Inline editing and pin placement refinement

On 19 November the owner explicitly requested tap-to-edit saved notes, save on Back, a top-right icon-only pin, separate pinned/regular card groups ordered by latest text edit, inline Area selection and no Unsorted label on home cards. This is authorized UI work using the existing V6 model. The burger menu remains deferred. The owner also authorized one parallel agent to prepare the next checkpoint; `Documentation/STAGE_7C_PRIORITY_URGENCY_PLAN.md` is a proposal, not approval for V7 migration. Keep UI reviews visual with real Simulator screenshots and short captions. See `Documentation/INLINE_EDITING_REVIEW.md` for this refinement's results.

The owner subsequently deferred priority and urgency: pinning is sufficient for now. Do not implement their proposed V7 upgrade. The current request is to discuss the next phase and storage choices before deciding scope; it does not authorize backup, sync, live Markdown or another storage implementation.

On 19 November the owner required two-way Obsidian editing for the first usable release, as the MacBook desktop route. A low-effort Mac app may be considered instead, but has not been selected and must support Areas, pins and adding photos, videos and audio. Do not silently cancel SYNC-09 or assume a multi-day Mac build is authorized. `Documentation/DESKTOP_ACCESS_DECISION.md` records the comparison; storage, attachment and platform implementation still need a concrete reviewed scope.

The owner then agreed to proceed with the bounded Mac feasibility check, conditional on preserving periodic portable iCloud/Markdown exports and folder/MCP access for external AI reflection and categorisation. `Documentation/PORTABLE_DATA_AI_PLAN.md` records the checkpoints. Do not interpret this as permission to connect AI accounts, upload notes, install dependencies, implement a complete Mac app or migrate storage without a reviewed design. Export alone is not a safe AI write-back path or a replacement for SYNC-09.

On 23 November, “Okay, lets continue” advanced the next documented checkpoint: `Documentation/PORTABLE_STORAGE_REVIEW.md` and `Documentation/PORTABLE_STORAGE_CONTRACT_DRAFT.md` propose a database-backed reconciled vault and safe AI result contract. Synthetic fixture consistency checks are recorded in `Documentation/PORTABLE_EXAMPLE_CHECKS.md`. This is a review artifact, not implementation approval. Obtain owner review before exporter/restore, storage schema or reconciliation changes. Keep the first usable release's two-way Obsidian requirement visible.

### Local backup and clean restore approved scope

On 23 November the owner replied “Approved” to the database-backed folder direction and first local export/clean-restore checkpoint. This authorizes the implemented `LocalBackup`/`PortablePersistence` foundation, Codable saved data, immutable portable files and restoration to a new staging library, with disposable Simulator verification. No V6 migration or running-library replacement was needed. See `Documentation/LOCAL_BACKUP_REVIEW.md` and `Documentation/LOCAL_BACKUP_VERIFICATION.md`: 69 tests pass, including 12 new backup cases, and the Release Simulator build passes. Actual generated synthetic exports are retained for review. This supersedes the preceding proposal-only boundary for this first checkpoint only; iCloud delivery, folder permissions, export/restore UI, live Obsidian reconciliation, AI write-back/MCP, media expansion and a full Mac app remain separate reviewable increments. Do not claim those integrations or physical-device acceptance. Stop for review before proceeding.

### Backup controls and selected-folder delivery approved scope

On 23 November the owner replied “Looks good. Move to next” after the local-backup foundation review. The explained increment authorises native export/restore controls, one-operation system folder access, Documents visibility, stable identity/history and durable separate read-only recovered libraries. See `Documentation/BACKUP_CONTROLS_REVIEW.md` and `Documentation/BACKUP_CONTROLS_VERIFICATION.md`: 75 unit/integration tests, four focused Simulator UI checks across runs and a Release build pass. No V6 migration or active-library replacement. This supersedes the earlier UI/folder-access deferral for this checkpoint only. Real iCloud delivery, phone acceptance, persistent bookmarks/schedules, active-library adoption/merge/deletion, live Obsidian reconciliation and AI/MCP remain separate. SYNC-09 is still required for the first usable release unless an accepted Mac alternative replaces it. Stop for owner review before another increment.

### Two-way vault design review

On 23 November the owner accepted backup controls and requested the next stage. `Documentation/OBSIDIAN_EDITING_REVIEW.md` and `Documentation/OBSIDIAN_RECONCILIATION_DESIGN.md` refine SYNC-09 as the next design checkpoint. They propose a bounded isolated document codec/pure reconciliation planner first, with no live-library mutations, schema upgrade, retained folder bookmark or account changes. This is a proposal for owner review, not approval to implement all listed checkpoints. Preserve the accepted database-plus-folder direction and separate immutable backups. Review durable journal, recovery, UI and permissions before integration. Stop for review at this checkpoint.

### Isolated vault foundation approved scope

On 23 November the owner replied “Sounds good. Lets move to next stage” to the bounded codec/pure-planner proposal. That foundation is implemented without live-library or Xcode-project linkage. See `Documentation/VAULT_FOUNDATION_REVIEW.md` and `Documentation/VAULT_FOUNDATION_VERIFICATION.md`: 42 isolated Swift checks and the iOS 18 minimum-target source type-check pass. Supported YAML is intentionally bounded; unknown values are preserved opaquely. Scan inputs/availability flags and protected-state tokens need trusted adapters before integration. Conflict alternatives currently live in returned values, not a crash-safe journal. No live schema/bookmark/permission change is approved. The next checkpoint is durable journal/recovery and UI/permission design review, before a disposable linked-vault pilot. Stop for owner review; SYNC-09 remains required for the first usable release.

### Vault recovery/UI design checkpoint

On 23 November the owner accepted the isolated foundation and requested the next stage. `Documentation/VAULT_RECOVERY_REVIEW.md` and `Documentation/VAULT_RECOVERY_DESIGN.md` are the resulting design artifacts: private file-backed journal alongside V6, observed-state restart recovery, generation-safe connection and conflict previews. They propose an isolated journal/fake-store build first; implementation, live repository adapter, retained bookmarks and UI integration remain review gates. No migration is proposed for this journal foundation. A later text-only disposable pilot does not remove full SYNC-09/media and phone acceptance requirements. Stop for review of the bounded journal/fake-store scope before implementation.

### Automatic latest-edit policy · owner override

On 23 November the owner explicitly required the latest version from any editor to win, without a conflict-resolution experience. `Documentation/LATEST_EDIT_POLICY.md` governs: automatically select the newest complete note state using recorded source edit times and deterministic tie/fallback rules; privately retain losing versions before replacement. Do not implement a conflict inbox/comparison/Use-Jot/Use-Obsidian/Keep-both flow. Reobserve/reselect stale plans automatically; corrupt input and access problems remain visible errors, never deletion. Offline clock/mtime limits must be disclosed honestly. This overrides earlier manual-resolution proposals and preferences, not the live-integration approval boundaries. The existing isolated planner still returns internal conflicts and lacks the new selector; do not claim this behaviour is implemented. Next journal proposal must cover ordering, replay and retained-version recovery. Stop after this documentation revision.

### Latest-edit recovery implementation approved scope

On 23 November the owner authorised continuing implementation after the automatic-latest-edit policy. The isolated private journal/selector and fake-store runner are implemented in `App/Interoperability/VaultRecovery.swift` and `VaultJournal.swift`, not linked into the running app. See `Documentation/RECOVERY_JOURNAL_REVIEW.md` and `Documentation/RECOVERY_JOURNAL_VERIFICATION.md`: 51 recovery checks (including 12 abrupt-process exit/reopen cases), 42 foundation regression checks and iOS 18 recovery source type-check pass. No migration, live library, bookmark or production adapter is active. Source-time ordering is best effort; replaced inputs remain private and no conflict-choice UI is authorised. Next increment is a disposable linked-library/conditional repository/folder-status integration, requiring owner review before activation.

The owner also explicitly requested parallel agents/work on separate branches: photo/video plan (subsequently approved for isolated implementation with defaults 10 photos per note and 60-second video, both configurable), Action Button/Control Centre plan, and a car voice-only conversational capture prototype. Their managed worktrees/branches remain separate from this source checkout. This is an explicit exception to the default no-delegation/no-extra-checkout rule for those tasks only; do not merge/recommit unrelated work. Car scope is greeting→offline voice capture, Pause/Resume, immediate Stop/save and confirmed Discard; eligibility, real microphone/voice engines and car UI remain separately unverified.

### Phone recording UX reference · pending addendum

On 23 November the owner reviewed the Action Button/Control Centre plan and requested a WhatsApp-like phone recording flow: start from the microphone, show duration/waveform, slide up to lock, pause/resume, paused playback, confirmed discard and Save instead of Send. The main visible action row should remain Discard / Pause-or-Resume / Save; Save ends and commits the note, with no inferred fourth permanent Stop control. Keep gesture/tap/accessibility paths consistent and prevent accidental save/discard on release. Do not infer a blanket change to interruption auto-save or original-audio retention. `PHONE_RECORDING_UX_REVIEW.md` in isolated branch `codex/voice-shortcuts-plan` holds the draft. The supplied video’s extracted audio is silent (native decoded PCM all zero); no narrated instructions were heard. The owner chose to type additional requirements; that addendum is pending. Do not implement this revised phone UI or call its scope complete before incorporating the addendum. No source app/model changes were made by this reference review. Media UI work continues independently in its isolated preview build.

### CarPlay screens · explicit continuation

On 24 November the owner objected that CarPlay app/widget screens had not been built despite implementation authorisation and instructed continuation. Native CarPlay scene/template and WidgetKit UI plus a clearly labelled isolated native preview are now the authorised checkpoint on `codex/car-capture-feasibility`. Do not stop at another flow-only foundation. Eligibility gates actual car microphone/runtime/release, not writing/rendering reviewable UI. Keep recording unavailable until truthful capability checks pass; no account/portal/signing-team/paid-service changes. Deliver screenshots, target builds and exact review/run instructions; distinguish native iPhone preview, WidgetKit rendering, real CarPlay environment and actual microphone/voice-engine evidence. `Documentation/WORKSTREAMS.md` is the owner’s navigation index; `Documentation/CARPLAY_REVIEW_GUIDE.md` is the stable CarPlay review entry point. The native UI checkpoint is now implemented: standalone Jot Car Preview app + real WidgetKit extension + genuine CPVoiceControlTemplate scene, Debug/Release builds pass and one Simulator UI journey passes with eight actual fixture-preview screenshots. Primary review is `Documentation/CARPLAY_UI_REVIEW.md` on the car branch. This is not a real CarPlay-host, widget-gallery, microphone or voice-engine validation. Stop for visual review before another car milestone.


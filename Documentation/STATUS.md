# Jot · current status

Updated 1 December 2026. This is the one page to read for where things stand. Update it at the end of every milestone.

## Where things are

- **Project folder:** `~/Developer/Jot`
- **GitHub:** [sharmishthabalwan/MyBrainApp](https://github.com/sharmishthabalwan/MyBrainApp), public. `main` holds everything listed under "In the app" and "Built but not connected".
- **Toolchain last used:** Xcode 27.2, iOS 27.2 Simulator. Minimum iOS is 18; transcription needs iOS 26.
- **Test device:** the owner's iPhone 18 Pro (iOS 27.2.1). Jot first ran on it on 29 November; results are under "First iPhone run" below. The owner's iPhone 15 Pro Max is also paired with the Mac but nothing has run on it.
- **Signing:** the owner's free Personal Team. Each developer puts their team ID in `Config/Local.xcconfig`, which is not committed. With a free account the installed app expires after 7 days and must be reinstalled from the Mac.

## In the app (on `main`)

Unless a row says otherwise, evidence is Simulator and fixture testing from earlier runs. On 29 November the 76 unit and integration tests passed on the iPhone 18 Pro Simulator; the UI tests were not re-run. Real-device results are in the next section.

| Feature | Notes |
| --- | --- |
| Text notes, edit, search | Optional titles, inline links, tap to edit |
| Share Sheet capture | Text and URLs through a local inbox |
| Voice recording and playback | Original audio kept; recovery after interruption. Old controls, not the new Pause/Resume design |
| Apple transcription | Manual, on-device, English (India) |
| Speech model download | When Apple's model is missing, a "Download speech model" button fetches it on the owner's tap. One Simulator unit test with a fixture engine; the real download worked on the iPhone |
| Export recording | Shares a copy of the original audio through the share sheet. No automated test; worked on the iPhone |
| Areas and pins | Manual Areas, a note can be in several. Data model version 6 on `main` |
| Note action bar: Delete, Move | Pull request 12, pending review. Delete is recoverable: the note moves to Recently deleted (library toolbar and Areas tab) with everything kept, and Restore puts it back exactly. Nothing is purged. Uses the version 7 `deletedAt` marker; no model change of its own. Star is not in this pull request. Simulator only |
| Backup and restore | Export to a chosen folder; restore opens a separate read-only copy |

## First iPhone run (29 November, iPhone 18 Pro)

Real-device evidence: the owner performed each check by hand on the phone and reported the result. Nothing here was automated on the device.

| Check | Result |
| --- | --- |
| Signed build installs and launches | Passed |
| Text notes: create, optional title, inline link, tap to edit, Back saves, search | Passed |
| Notes survive closing and reopening the app | Passed |
| Microphone permission, record, save, playback | Passed |
| Transcription | Failed at first: Apple's speech model was not installed. Passed after the new in-app download; the owner judged the transcript accurate |
| Export recording | Passed |
| Recording with the phone locked or the app in the background | Not as wanted. The app stops and saves the recording on leaving the foreground, by its current design. The owner wants recording to continue; this is in the recording UX rework |
| Offline note and recording (Airplane Mode) | Not yet tested |
| Areas and pins | Not yet tested |
| Share Sheet from Safari | Not yet tested |
| Backup to real iCloud Drive | Not yet tested |

Owner feedback from this run: recording should start in place rather than on a separate screen, with Pause, paused playback, Resume, confirmed Delete and the record control turning into Save. While recording continues in the background, a lock screen and Dynamic Island widget should show a recording indicator, a running counter and a Stop that saves. A first mockup of that widget has been shown to the owner; it is not built.

## Inline phone recording (pull request 7, merged)

29 November 2026. Tapping the mic on All starts recording right there: the bottom bar grows into a panel showing the duration and waveform, with Delete · Pause/Resume · Save. Pause is instant; while paused the person can play back what they have so far, then Resume. Delete asks first and leaves the recording paused if kept. Save, which sits where the mic was, creates a new voice note that can be given a title and text like any other note. The panel stays visible if a note is opened mid-recording.

- **Background and lock screen:** recording no longer stops on leaving the app. The app declares the audio background mode. Calls and other interruptions, a disconnected microphone, an audio-system restart and the ten-minute limit still stop the recording and save what was captured.
- **How pause works:** each stretch between pauses is recorded to its own uncompressed CAF file. CAF leaves its length open until the file is closed, so a stretch stays readable even if iOS ends Jot mid-recording (checked by copying a file while it was still being written). Save encodes all stretches once into the AAC original. Stretches use about 5.8 MB a minute until Save; the saved note is about 0.5 MB a minute.
- **Recovery (1 December, branch `claude/auto-recover-recordings`):** a recording left unsaved because Jot was closed is saved as a note by itself on the next launch, exactly like Save, and transcribed automatically. The note's text says "Recording stopped at 0:06 because Jot was closed." (app-written, editable). A card on the home screen says "Recording recovered" with an "Open note" button. Only unsafe cases stay under "Unfinished recordings" for review, each with its own card: a conflict with an existing note, no readable audio, or a save that fails. Relaunching mid-recovery never creates a second note; a recording in progress is never touched; no audio is deleted. A stretch that cannot be read is kept under `Kept/<note id>/` in Jot's private files and reported once by a card; backup/export of kept parts is a follow-up. Owner's real-iPhone force-quit test on 1 December: audio and transcript survived.
- **Automatic transcription:** one minute after a voice note is saved, Jot transcribes it on the iPhone with Apple's model and stores the transcript with the note. It is shown on the note screen and found by search. It runs only while Jot is open and not recording. It never downloads the speech model (that stays a tap) and never changes the note's own text. iOS does not let a suspended app wake itself a minute later, so a note saved just before leaving Jot is transcribed the next time Jot is opened. Failed or cancelled attempts retry then too; a recording with no speech is not retried. It also works through older voice notes without a transcript, one at a time, newest first (owner decision, 30 November).
- **For the Live Activity:** the recorder belongs to the library (`LibraryStore.recorder`), so code outside the panel can read `phase` and `elapsed` and call `save()`.
- **No data-model change in the recording work.** Data model version 7 (pull request 10) later allowed several recordings per note.
- **Evidence:** 87 unit tests and 10 recording and transcription UI tests pass in the Simulator with generated audio and a generated transcript. In a full suite run, four older UI tests (Areas filing, backup export, Insights swipe, largest-text library audit) also fail on the untouched base commit, so they predate this work. The five Share Sheet tests need the share test host app installed. A signed build is installed on the owner's iPhone 18 Pro. Microphone, background, lock-screen, call and real transcription behaviour have **not** yet been checked on the phone.
- **Not built here:** the Live Activity (another session), Shortcuts and Control Centre entry, several recordings per note (parked by the owner).
- **Review round, 30 November:** the interruption message closes by itself 10 seconds after the call ends and has a close cross; the capture bar, recording panel and message use the glass style (iOS 26 and later; a thin material on older iOS) with the background running underneath. Older voice notes are now transcribed automatically too. Evidence: 88 unit tests and the 10 recording and transcription UI tests pass in the Simulator; on-phone checks 4 (message), 7 (older notes) and the new look are pending.
- **Architect review fixes (30 November):** stretches recorded as CAF so audio survives iOS ending Jot; unreadable parts kept under `Kept/<note id>/` and reported once; Save and Delete wait for Resume; starting a recording cancels automatic transcription; recovery never touches a draft started in this run. 94 unit tests pass in the Simulator (one uses Simulator microphone input); 10 of 12 recording and transcription UI tests passed under heavy machine load, the other two need a re-run. Real-device checks still pending.
- **Note screen actions (Delete, Move):** pull request 12. Delete reworked on 1 December to the owner's recoverable rule: no permanent delete, no automatic emptying. A note cannot be deleted while a recording for it is still being saved; an unsaved edit is saved first. Star is left out: a stored star needs a version 8 model, which awaits the owner's approval; if approved it becomes its own small pull request.

## In flight

| Branch | Work | State |
| --- | --- | --- |
| `claude/auto-recover-recordings` | Recovered recordings save themselves; notice cards for recovery messages | Pull request open; Simulator-tested |
| `claude/recording-ux-42b615` | Inline phone recording, background capture, automatic transcription (pull request 7) | Merged into `main` |
| `claude/cranky-davinci-54a8b5` | Data model version 7: several recordings per note, photo and video records, text-edit time, deletion marker; backup format 2 | Merged (pull request 10). No screens changed. One-way: export a backup on the phone before installing |
| `claude/note-actions-bar-d28d89` | Note screen actions: Delete to Recently deleted (recoverable) and Move. | Pull request 12 open for review |
| `milestone/watch-recorder` | First Apple Watch app: record and keep voice notes on the Watch alone | Merged (pull request 11). Simulator-tested with generated audio; see "Apple Watch app" below |

## Apple Watch app (first build, branch `milestone/watch-recorder`)

- **What it does:** one screen with a large Record button; while recording, elapsed time, Pause/Resume, Save (primary) and a confirmed Discard. Saved recordings stay on the Watch in a "Waiting for phone" list (time and duration). No playback, no deletion of saved recordings, no network code. Nothing is sent to the iPhone yet.
- **Targets:** `JotWatch` (watchOS 11.0 minimum, the newest watchOS an iOS 18 iPhone can pair with), `JotWatchTests`, `JotWatchUITests`, scheme `JotWatch`. Bundle ID `local.mybrainapp.preview.watchkitapp`. It is a watch-only app for now and is not embedded in the iPhone app; the iPhone targets are unchanged.
- **Storage:** 16 kHz mono PCM in CAF files under the Watch app's Application Support, each with a stable ID, start and save times, duration, byte count and SHA-256. A recording cut off by an app exit is repaired and kept as a saved recording at next launch; recovery never touches the recording in progress, carries on past a draft it cannot finish, and rebuilds a damaged manifest from the audio. If the system ends the recorder, the screen shows "Stopped", Resume is withdrawn and Save keeps the audio. About 1.9 MB per minute.
- **Shared code for the transfer step:** `App/WatchCapture` (store, CAF repair, recorder, and `WatchHandoffRecord`, the record the iPhone will receive). The phone side will need to accept or convert CAF audio; the phone's own recordings are AAC.
- **Evidence:** Watch Simulator only. 24 unit tests (store, checksum, recovery of damaged and cut-off files, recovery during a live recording) and 4 UI journeys (record, pause, resume, save, relaunch; recovery after app exit; recorder stopped by the system; confirmed discard) with generated audio.
- **Untested until run on the owner's Watch:** the microphone and its permission prompt, recording with the wrist down or the screen off (uses the `audio` background mode; Apple documents this mode for playback, and an Apple engineer states recording continues in the background if started in the foreground), use without the phone, and whether a free Personal Team can install it. Owner script: `Documentation/WATCH_DEVICE_TEST.md`.

## Built but not connected

| Work | Where | State |
| --- | --- | --- |
| Obsidian codec, planner, recovery journal | `App/Interoperability`, on `main` | Passes its own isolated checks. Not in the app target. No live folder access exists |
| Shortcut and Control Centre entry | branch `codex/voice-shortcuts-plan` | Separate preview app, Simulator-tested with fixtures. Its recording controls are now integrated (see above) |
| Photo notes | branch `codex/media-capture-plan` | Separate preview. Video capture and player not built |
| CarPlay scene and widget preview | branch `codex/car-capture-feasibility` | Builds and renders in a preview. No real CarPlay, microphone or voice engine |
| Obsidian folder check (test screen) | branch `milestone/obsidian-folder-check`, pull request open | Backups → Test → Obsidian folder check. Picks a folder once and saves a bookmark. Opening the screen restores access and lists Markdown files by metadata only. Jot writes, reads back and removes only `Jot-access-check.md`, and only when the owner taps a button. Copyable pass/fail summary. Jot does not touch the folder at app launch. Unit and Simulator UI tests with a local synthetic folder. **iCloud/Obsidian behaviour on the iPhone is untested** until the owner runs the five-minute script in the pull request |

The three `codex/*` branches were built against an older baseline. Integrate their intended pieces into current `main`; do not copy their whole `App` folder over it.

## Data model version 7 (branch `claude/cranky-davinci-54a8b5`, not on `main`)

Storage only; the one visible change is that "Last edited" on a note now shows the last text edit. Evidence (30 November):
- 101 unit and integration tests pass on an iPhone 17 Simulator (iOS 27.2), after merging current `main`. They include a migration test from a version 6 store, a version 6 store with a note missing its dates, and the restore of a real backup written by the version 6 app (`Tests/Fixtures/V6Backup`).
- An upgrade in place on the Simulator (the version 6 app from `main`, then version 7 installed over it, no uninstall) kept every note, pin, Area, recording and transcript. The audio checksum was unchanged.
- UI tests compared with `main` (30 November, one Simulator, one run at a time): 18 of 29 pass on the branch, and all 11 failures also fail on `main`. No regression. The pull request has the per-test table.

Not tested on a real iPhone.

- A note can hold several recordings (`AudioAsset.position`) and photo or video records (`MediaAsset`). `NoteRepository.appendRecording`, `addMedia`, `reorderMedia` and `media(noteID:)` exist; no screen uses them yet. `Note.audio` still returns the first recording for existing screens.
- `textEditedAt` changes only when title or body text changes; library order uses it. Existing notes took their `updatedAt`.
- `deletedAt` exists, but nothing sets it: there is still no delete action. A note that has it is left out of the library, search, Area members and media lists, and cannot be changed. Recovery, the stray-audio check and backups still count it, so its audio is never orphaned. Backups include such notes, with no marker in their Markdown; that is for the owner to decide with the delete feature.
- Backups are now format 2 (`jot.snapshot.v2`). Format 1 backups from the version 6 app still restore. An older build cannot open a version 7 library or a format 2 backup.
- Photo and video files are expected in `Media/Files/` beside the library. Copying them in is the photo-notes feature's job. Starting a recording for an existing note needs a small `AudioVault` change, left to the multi-recording feature.

## Not started

Watch-to-iPhone transfer, Android app, photo and video capture screens, several-recordings screens (parked; their storage is in version 7), AI reflection.

## Open gates

- **Real iPhone:** microphone, permission prompt, playback and transcription are confirmed. Still open: offline behaviour, Share Sheet from real apps, backup to real iCloud Drive, Areas and pins, and recording while locked.
- **Apple Developer account:** the owner has a free Apple ID. Paid enrolment is needed for CarPlay and the App Store, and is the owner's step.
- **CarPlay permission:** must be requested from Apple after enrolment; approval is not guaranteed. Rules researched 30 November in `Documentation/CARPLAY_SIRI_RULES.md`: the only route to recording on the car screen is the voice-based conversational category, and a record-only app's fit is uncertain. Siri-in-car and background recording start are unproven. Request draft and enrolment checklist are in that file.
- **Obsidian:** whether the iPhone app can reliably read and write the Obsidian iCloud folder is unproven. The folder check screen exists to answer this; the owner's phone run is the evidence.
- **Android Auto:** whether a note-capture app qualifies is unverified.
- **Apple Watch:** microphone, wrist-down recording, use without the phone and Personal Team install are unproven until the owner runs `Documentation/WATCH_DEVICE_TEST.md`.

## Planned order

1. Run the app on the owner's iPhone and fix what breaks. Partly done: see "First iPhone run"; four checks remain.
2. Integrate the new recording controls and the Control Centre entry. Recording controls are in flight; then the lock screen and Dynamic Island recording widget.
3. Thin on-device Obsidian folder test, then a text-only two-way pilot, then media.
4. Photo notes. Several recordings per note is parked as a feature; its storage is already in the version 7 migration (pull request 10), so a later screen needs no further model change.
5. Apple Watch app. First build (record and keep on the Watch) is on `milestone/watch-recorder`; next is transfer to the iPhone, then Pin and Area after saving.
6. CarPlay, once Apple grants the permission.
7. App Store release.
8. Android, after the iPhone version is released (owner decision, 29 November).

In parallel, the owner starts paid Apple Developer enrolment so the CarPlay request can be filed early.

## Known issues

- Recording stops and saves when the app leaves the foreground (real-device, 29 November). Being changed in the recording UX rework.
- One contrast finding at the largest text size.
- One Safari Share Sheet UI test is unreliable in automation.
- `Documentation/mission-map` and `Documentation/screen-gallery` are snapshots from 28 November and are not kept current. Older review documents and the handoff refer to the previous iCloud folder path.

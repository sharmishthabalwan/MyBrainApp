# Jot · current status

Updated 30 November 2026. This is the one page to read for where things stand. Update it at the end of every milestone.

## Where things are

- **Project folder:** `~/Developer/Jot`
- **GitHub:** [sharmishthabalwan/MyBrainApp](https://github.com/sharmishthabalwan/MyBrainApp), public. `main` holds everything listed under "In the app" and "Built but not connected".
- **Toolchain last used:** Xcode 27.2, iOS 27.2 Simulator. Minimum iOS is 18; transcription needs iOS 26.
- **Test device:** the owner's iPhone 15 Pro Max. Nothing has run on it yet.

## In the app (on `main`)

Evidence for all of these is Simulator and fixture testing from earlier runs. On 29 November the app and all tests were compiled successfully; tests were not re-run.

| Feature | Notes |
| --- | --- |
| Text notes, edit, search | Optional titles, inline links, tap to edit |
| Share Sheet capture | Text and URLs through a local inbox |
| Voice recording and playback | Original audio kept; recovery after interruption. Old controls, not the new Pause/Resume design. Replaced by the inline recorder below once its pull request is merged |
| Apple transcription | Manual, on-device, installed languages only |
| Areas and pins | Data model version 6 |
| Backup and restore | Export to a chosen folder; restore opens a separate read-only copy |

## Inline phone recording (branch `claude/recording-ux-42b615`, pull request open)

29 November 2026. Tapping the mic on All starts recording right there: the bottom bar grows into a panel showing the duration and waveform, with Delete · Pause/Resume · Save. Pause is instant; while paused the person can play back what they have so far, then Resume. Delete asks first and leaves the recording paused if kept. Save, which sits where the mic was, creates a new voice note that can be given a title and text like any other note. The panel stays visible if a note is opened mid-recording.

- **Background and lock screen:** recording no longer stops on leaving the app. The app declares the audio background mode. Calls and other interruptions, a disconnected microphone, an audio-system restart and the ten-minute limit still stop the recording and save what was captured.
- **How pause works:** each stretch between pauses is recorded to its own file. Stopping a file is the only documented way to make it complete, so this is what makes paused playback possible. Save joins the stretches into the one original. A recording that was never paused keeps its exact recorded bytes. Joining re-encodes paused recordings once, at the same quality settings.
- **Recovery:** if Jot is closed while paused, the stretches are recovered on the next launch under "Unfinished recordings". If it is closed while actively recording, the stretch in progress cannot be read; it is moved aside and kept, and the earlier stretches are recovered.
- **Automatic transcription:** one minute after a voice note is saved, Jot transcribes it on the iPhone with Apple's model and stores the transcript with the note. It is shown on the note screen and found by search. It runs only while Jot is open and not recording. It never downloads the speech model (that stays a tap) and never changes the note's own text. iOS does not let a suspended app wake itself a minute later, so a note saved just before leaving Jot is transcribed the next time Jot is opened. Failed or cancelled attempts retry then too; a recording with no speech is not retried. It also works through older voice notes without a transcript, one at a time, newest first (owner decision, 30 November).
- **For the Live Activity:** the recorder belongs to the library (`LibraryStore.recorder`), so code outside the panel can read `phase` and `elapsed` and call `save()`.
- **No data-model change.** Still one recording per note.
- **Evidence:** 87 unit tests and 10 recording and transcription UI tests pass in the Simulator with generated audio and a generated transcript. In a full suite run, four older UI tests (Areas filing, backup export, Insights swipe, largest-text library audit) also fail on the untouched base commit, so they predate this work. The five Share Sheet tests need the share test host app installed. A signed build is installed on the owner's iPhone 18 Pro. Microphone, background, lock-screen, call and real transcription behaviour have **not** yet been checked on the phone.
- **Not built here:** the Live Activity (another session), Shortcuts and Control Centre entry, several recordings per note (parked by the owner).
- **Review round, 30 November:** the interruption message closes by itself 10 seconds after the call ends and has a close cross; the capture bar, recording panel and message use the glass style (iOS 26 and later; a thin material on older iOS) with the background running underneath. Older voice notes are now transcribed automatically too. Evidence: 88 unit tests and the 10 recording and transcription UI tests pass in the Simulator; on-phone checks 4 (message), 7 (older notes) and the new look are pending.
- **Note screen actions (Delete, Move, Star):** separate milestone on branch `claude/note-actions-bar-d28d89`; Recently deleted and Star add data-model version 7 (owner approved 30 November).

## Built but not connected

| Work | Where | State |
| --- | --- | --- |
| Obsidian codec, planner, recovery journal | `App/Interoperability`, on `main` | Passes its own isolated checks. Not in the app target. No live folder access exists |
| Shortcut and Control Centre entry | branch `codex/voice-shortcuts-plan` | Separate preview app, Simulator-tested with fixtures. Its recording controls are now integrated (see above) |
| Photo notes | branch `codex/media-capture-plan` | Separate preview. Video capture and player not built |
| CarPlay scene and widget preview | branch `codex/car-capture-feasibility` | Builds and renders in a preview. No real CarPlay, microphone or voice engine |

The three `codex/*` branches were built against an older baseline. Integrate their intended pieces into current `main`; do not copy their whole `App` folder over it.

## Not started

Apple Watch app, Android app, video notes, several recordings per note (parked), AI reflection.

## Open gates

- **Real iPhone:** microphone, permissions, offline behaviour, Share Sheet from real apps, backup to real iCloud Drive.
- **Apple Developer account:** the owner has a free Apple ID. Paid enrolment is needed for CarPlay and the App Store, and is the owner's step.
- **CarPlay permission:** must be requested from Apple after enrolment; approval is not guaranteed.
- **Obsidian:** whether the iPhone app can reliably read and write the Obsidian iCloud folder is unproven.
- **Android Auto:** whether a note-capture app qualifies is unverified.

## Planned order

1. Run the app on the owner's iPhone and fix what breaks.
2. Integrate the new recording controls (done on its branch, awaiting review) and the Control Centre entry.
3. Thin on-device Obsidian folder test, then a text-only two-way pilot, then media.
4. Photo notes. Several recordings per note is parked for a later, separate migration.
5. Apple Watch app.
6. CarPlay, once Apple grants the permission.
7. App Store release.
8. Android, after the iPhone version is released (owner decision, 29 November).

In parallel, the owner starts paid Apple Developer enrolment so the CarPlay request can be filed early.

## Known issues

- One contrast finding at the largest text size.
- One Safari Share Sheet UI test is unreliable in automation.
- `Documentation/mission-map` and `Documentation/screen-gallery` are snapshots from 28 November and are not kept current. Older review documents and the handoff refer to the previous iCloud folder path.

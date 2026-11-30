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
| Voice recording and playback | Original audio kept; recovery after interruption. Old controls, not the new Pause/Resume design |
| Apple transcription | Manual, on-device, installed languages only |
| Areas and pins | Data model version 6 |
| Backup and restore | Export to a chosen folder; restore opens a separate read-only copy |

## Built but not connected

| Work | Where | State |
| --- | --- | --- |
| Obsidian codec, planner, recovery journal | `App/Interoperability`, on `main` | Passes its own isolated checks. Not in the app target. No live folder access exists |
| New phone recording controls, shortcut and Control Centre entry | branch `codex/voice-shortcuts-plan` | Separate preview app, Simulator-tested with fixtures |
| Photo notes | branch `codex/media-capture-plan` | Separate preview. Video capture and player not built |
| CarPlay scene and widget preview | branch `codex/car-capture-feasibility` | Builds and renders in a preview. No real CarPlay, microphone or voice engine |
| Obsidian folder check (test screen) | branch `milestone/obsidian-folder-check`, pull request open | Backups → Test → Obsidian folder check. Picks a folder once, saves a bookmark, checks access when Jot opens, lists Markdown files by metadata, writes/reads/removes only `Jot-access-check.md`, copyable pass/fail summary. Unit and Simulator UI tests with a local synthetic folder. **iCloud/Obsidian behaviour on the iPhone is untested** until the owner runs the five-minute script in the pull request |

The three `codex/*` branches were built against an older baseline. Integrate their intended pieces into current `main`; do not copy their whole `App` folder over it.

## Not started

Apple Watch app, Android app, video notes, several recordings per note, automatic transcription, AI reflection.

## Open gates

- **Real iPhone:** microphone, permissions, offline behaviour, Share Sheet from real apps, backup to real iCloud Drive.
- **Apple Developer account:** the owner has a free Apple ID. Paid enrolment is needed for CarPlay and the App Store, and is the owner's step.
- **CarPlay permission:** must be requested from Apple after enrolment; approval is not guaranteed.
- **Obsidian:** whether the iPhone app can reliably read and write the Obsidian iCloud folder is unproven. The folder check screen exists to answer this; the owner's phone run is the evidence.
- **Android Auto:** whether a note-capture app qualifies is unverified.

## Planned order

1. Run the app on the owner's iPhone and fix what breaks.
2. Integrate the new recording controls and the Control Centre entry.
3. Thin on-device Obsidian folder test, then a text-only two-way pilot, then media.
4. Photo notes, then several recordings per note and automatic transcription (next data-model migration).
5. Apple Watch app.
6. CarPlay, once Apple grants the permission.
7. App Store release.
8. Android, after the iPhone version is released (owner decision, 29 November).

In parallel, the owner starts paid Apple Developer enrolment so the CarPlay request can be filed early.

## Known issues

- One contrast finding at the largest text size.
- One Safari Share Sheet UI test is unreliable in automation.
- `Documentation/mission-map` and `Documentation/screen-gallery` are snapshots from 28 November and are not kept current. Older review documents and the handoff refer to the previous iCloud folder path.

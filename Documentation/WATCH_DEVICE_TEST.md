# Apple Watch · owner test script

For the first Jot Watch build (record and keep voice notes on the Watch alone; nothing is sent to the iPhone yet). About 15 minutes. Use throwaway speech, not real notes.

Automated tests only used generated audio in the Watch Simulator. The microphone, recording with the wrist down or the screen off, and use without the phone have **not** been tested and are what this script checks.

## Install

1. Make sure `Config/Local.xcconfig` holds your team ID (the same file the iPhone app uses).
2. Unlock the Watch, keep it on your wrist and near the Mac. On the Watch, turn on Developer Mode if asked (Settings > Privacy & Security > Developer Mode), then restart it.
3. In Xcode, choose the **JotWatch** scheme and your Apple Watch as the destination, then press Run. The first install can take several minutes.
4. If Xcode reports a signing problem, take a screenshot of the message. A free Personal Team allows three apps on a device; if the limit is hit, Xcode says so.

Record what happens at each step: Passed, Failed (with what you saw), or Not tested.

## Checks

| # | Check | Expected |
| --- | --- | --- |
| 1 | Open Jot on the Watch and tap the red microphone | Asks for microphone access once. After Allow, the timer starts and "Recording" shows |
| 2 | Speak for about 10 seconds, tap Pause, wait 5 seconds, tap Resume, speak again | Timer stops while paused and continues after Resume |
| 3 | Tap Save | Back on the main screen; "Waiting for phone" shows 1 |
| 4 | Open "Waiting for phone" | One row with today's time and a duration close to what you recorded |
| 5 | Start a recording, then lower your wrist for 30 seconds while speaking; raise it and tap Save | Timer kept counting while the wrist was down; saved duration includes that time. **Key unknown** |
| 6 | Start a recording, press the Digital Crown to go to the watch face, speak for 30 seconds, reopen Jot, tap Save | Recording continued in the background. **Key unknown** |
| 7 | Turn on Airplane Mode on the iPhone (or leave the iPhone at home) and do one short recording on the Watch | Recording and Save work exactly as before |
| 8 | Start a recording, tap the bin, then the ✕ at the top left; then tap the bin again and Discard | After ✕ the recording continues; after Discard it is gone and the count does not change |
| 9 | Start a recording, then force-quit Jot (press the side button, swipe Jot away) without saving. Reopen Jot | "Recovered 1 unfinished recording" and the count went up by one |
| 10 | Close and reopen Jot | Saved recordings are all still listed |

There is no playback on the Watch in this version, so the audio itself cannot be heard yet. It will be checked when transfer to the iPhone is built.

## What to send back

The table filled in, plus any screenshots of errors (press the side button and Digital Crown together to take one on the Watch).

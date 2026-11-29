# Voice shortcut navigation · isolated review

25 November 2026 · **S1 navigation implemented and Simulator-checked.** It opens the existing recorder ready to record; it never starts, pauses or saves microphone audio in the intent handler. This is not full Action Button/Control Centre acceptance.

## What changed

An Apple OpenIntent and preconfigured App Shortcut target voice capture. Navigation waits for foreground/library/recovery readiness, returns from Areas to All, preserves another open form, coalesces requests and keeps an existing recording session. Requests expire after 30 seconds rather than unexpectedly opening much later. Recovered audio is surfaced before creating a new draft.

The normal home Record option retains automatic start. Only the S1 shortcut route passes `autoStart: false`. The independent new phone controls overlay has not been combined into this preview yet.

## Screenshots

These captures use a DEBUG-only bridge that calls the actual intent's perform method. They demonstrate app-side navigation, not Siri, the system Shortcuts gallery or hardware invocation.

| Cold-launch request → ready recorder | Areas before invocation | Foreground request → ready recorder |
| --- | --- | --- |
| ![Cold request](Images/VoiceShortcuts/Shortcut-01-Ready-recorder.png) | ![Areas](Images/VoiceShortcuts/Shortcut-02-Before-invocation.png) | ![Foreground request](Images/VoiceShortcuts/Shortcut-03-Foreground-recorder.png) |

## Verification

- Two focused Simulator UI journeys passed: cold launch waits for startup then opens the ready recorder; invocation from Areas opens the ready recorder. Both assert no Stop/active-recording control is present. Generated fixtures; microphone off.
- 13 native navigation assertions passed: duplicate requests, inactive/loading/modal gates, existing-session return, consume-once, expiry and renewed request.
- Three shortcut component sources passed iOS 18 type-check. Debug app/test build passed and generated App Intents metadata contains OpenJotVoiceCapture. The intent declares local-device authentication; actual unlock behaviour is not tested.
- First integration build found an initializer argument-order error; corrected before the passing run. Final UI evidence: `/private/tmp/JotShortcutUIFixed.xcresult` and `/private/tmp/JotShortcutUIFixed.log`. Native checks: `/private/tmp/JotVoiceNavigationChecks`; minimum-OS type-check: `/private/tmp/JotShortcutIOS18.log`.

## Open this preview

Retained project: `/private/tmp/MyBrainApp-VoiceShortcut-eewrifev/MyBrainApp.xcodeproj`. Scheme **MyBrainApp**, app **Jot Shortcut Preview**, isolated bundle `local.mybrainapp.shortcutharness`. Add `--ui-test-store <disposable UUID> --audio-test-fixture --shortcut-test-controls` to its Run arguments to show the test bridge, or `--shortcut-open-on-launch` for the cold-launch route.

Reproduce from `Prototypes/VoiceShortcuts/prepare_preview.py` in the existing voice branch using `--source` pointing to the current original checkout. The script copies current App/Tests/project read-only, records source/overlay hashes, and changes only the temporary copy. Do not merge the stale app sources from that branch over the current app.

## Remaining

**S2 update:** [Actual Control Centre opening now passes in Simulator](CONTROL_CENTRE_REVIEW.md), including closed-app opening. The S1 evidence above remains its own earlier checkpoint.

System Shortcuts/Siri invocation, Action Button assignment, locked-device behaviour and microphone/device tests remain pending. S2 adds the separate checked Control Centre widget. One-press recording/Live Activity remains a later checkpoint. No assignment/account setting was changed. Original app, data model, permission purpose strings and user recordings are untouched; no commit, merge or push.

Official contracts checked: [OpenIntent](https://developer.apple.com/documentation/appintents/openintent), [AppShortcutsProvider](https://developer.apple.com/documentation/appintents/appshortcutsprovider), [authentication policy](https://developer.apple.com/documentation/appintents/appintent/authenticationpolicy). Declaration/build evidence does not establish system-host execution.

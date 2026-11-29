# Jot Car Preview · native UI review

**25 November update:** The horizontal 5:3 layout and full-display screenshot journey now pass. [Open the current short review](</Users/mauve/Library/Mobile Documents/iCloud~md~obsidian/Documents/MyBrainApp/Documentation/CARPLAY_LANDSCAPE_REVIEW.md>). The portrait images below preserve the earlier checkpoint.

24 November 2026 · Branch `codex/car-capture-feasibility`.

**Open the separate app named Jot Car Preview.** This is a working native screen/control preview with a conspicuous **Fixture preview · microphone off** label. It is not your live Jot library and does not create real notes.

The branch now includes a genuine `CPTemplateApplicationSceneDelegate`/`CPVoiceControlTemplate` implementation and an actual embedded WidgetKit extension. Both compile. The phone preview shares their state/copy and the exact SwiftUI widget face; its full-screen controls are a native preview, **not a screenshot of Apple’s CarPlay renderer**.

## Review the steps

Use Car controls → Try voice capture. The scripted greeting transitions to the listening state. Pause/Resume and Stop act without confirmation. Discard opens confirmation; Keep recording cancels it. The Widget tab renders the exact small-widget face and lets you try the fixture flow.

All images below are actual iPhone Simulator captures of the native fixture preview. They do not show Apple’s CarPlay renderer or real voice capture.

| Ready | Greeting |
| --- | --- |
| ![Ready](Images/CarPlayUI/Car-01-Ready.png) | ![Greeting](Images/CarPlayUI/Car-02-Greeting.png) |

| Listening controls | Paused / Resume |
| --- | --- |
| ![Recording state](Images/CarPlayUI/Car-03-Recording.png) | ![Paused](Images/CarPlayUI/Car-04-Paused.png) |

| Discard confirmation | Demo saved |
| --- | --- |
| ![Confirm discard](Images/CarPlayUI/Car-05-Confirm-discard.png) | ![Saved](Images/CarPlayUI/Car-06-Demo-saved.png) |

| Confirmed draft discard | Exact shared WidgetKit face |
| --- | --- |
| ![Discarded](Images/CarPlayUI/Car-07-Discarded.png) | ![Widget face in preview host](Images/CarPlayUI/Car-08-Widget.png) |

**Passed:** one complete native Simulator UI journey, covering all eight states above, Resume, cancellation of Discard, and widget-face tap through the app URL handler back into the greeting/listening flow. `/private/tmp/JotCarNativeUI.xcresult` and `/private/tmp/JotCarNativeUITest.log` record the passing run. No largest-text/VoiceOver audit was run for this preview.

## Open and run this branch

From this worktree, open:

`Prototypes/CarVoiceCapture/Native/JotCarPreview.xcodeproj`

Choose **JotCarPreview → iPhone 18 Pro Max → Run**. The installed app’s display name is **Jot Car Preview**; bundle ID `local.jot.carpreview`. Its extension is `local.jot.carpreview.widget`. No main-app installation or data migration is involved.

```sh
xcodebuild -project Prototypes/CarVoiceCapture/Native/JotCarPreview.xcodeproj -scheme JotCarPreview -configuration Debug -destination 'platform=iOS Simulator,id=529DDE9E-41D3-4876-98A9-3397D106DF17' -derivedDataPath /private/tmp/JotCarNative CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- build
```

## Working versus still gated

- **Implemented:** native preview app, genuine CarPlay scene/template code, real WidgetKit small-widget extension, shared presentation model/face and fixture button transitions. Debug app/widget build and test-build passed: `/private/tmp/JotCarNativeBuild.log`, `/private/tmp/JotCarNativeBuildTests.log`. **Final Release app/widget build passed**; verification is recorded at `/private/tmp/JotCarNativeReleaseFinal.log`.
- **Not connected:** real car microphone, speech/TTS, offline command engine, production note save/recovery and car entitlement/profile. The actual CarPlay scene attempts the voice flow on connection, then shows Unavailable because its recording adapter/capabilities are unconfigured; it never treats fixture readiness as real approval. The widget uses the supported small-widget URL route to open the fixture preview; recording in a vehicle is not enabled. No widget-gallery or real car-host execution is claimed.
- **No live app changes:** this is a standalone project under `Prototypes/CarVoiceCapture/Native`; no original app target, signing team, paid account, model, microphone permission, commit or push was changed.

## Actual CarPlay host testing

For iOS 27+, Apple’s documented workflow is a **connected real iPhone**, run the app on that phone, open Xcode’s **Device Hub**, select the phone, then **Device → CarPlay Simulator**. The app also needs the matching approved capability, entitlement and provisioning profile to appear. This is different from launching the phone Simulator preview above. DeviceHub.app is installed inside Xcode; no additional CarPlay tool was installed. No connected-phone/CarPlay session was run in this milestone. [Apple’s exact workflow](https://developer.apple.com/documentation/carplay/testing-your-app-in-carplay-simulator).

The owner’s voice-only conversation scope is preserved. No online LLM or full Android app is introduced. Stop for visual review before live microphone/entitlement integration.

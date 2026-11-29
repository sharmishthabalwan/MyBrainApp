# CarPlay · one review guide

Updated 25 November 2026. Branch: `codex/car-capture-feasibility`.

## Review now: Jot Car Preview

**Latest: [horizontal 5:3 screenshots and short review](CARPLAY_LANDSCAPE_REVIEW.md).** The revised landscape journey passes with eight full-display screenshots. Use this review for the current layout; the earlier portrait review below records the previous checkpoint.

**[Open the UI screenshots and walkthrough](</Users/mauve/.codex/worktrees/car-capture-feasibility/MyBrainApp/Documentation/CARPLAY_UI_REVIEW.md>).** The native app, actual WidgetKit extension and genuine CarPlay scene code build successfully. One complete Simulator UI journey passed: greeting/listening, Pause/Resume, Stop, confirmed/cancelled Discard and tapping the shared widget face back into capture. Eight real Simulator screenshots are in that review.

The app is a **fixture preview with microphone off**. It creates no real notes, and its phone screen is not Apple’s CarPlay renderer. The widget face shown there is the same SwiftUI face as the compiled extension; widget-gallery and real CarPlay-host execution are not yet verified.

Open this Xcode project:

`/Users/mauve/.codex/worktrees/car-capture-feasibility/MyBrainApp/Prototypes/CarVoiceCapture/Native/JotCarPreview.xcodeproj`

Select scheme **JotCarPreview**, choose an **iPhone 18 Pro Max Simulator**, then Run. Open the app named **Jot Car Preview**. Try **Car controls → Try voice capture**, then **Widget**. Test the buttons, not your actual voice at this checkpoint.

Scope: local greeting → offline voice capture; Pause/Resume, immediate Stop/save and confirmed Discard. Actual microphone, speech engines, production persistence and category eligibility remain pending.

## Where you will review the UI

1. **Isolated native preview:** use **Jot Car Preview** and the walkthrough above. A regular Simulator preview can show controls and states; it is not proof that a car microphone session works.
2. **Real CarPlay environment:** after app/widget integration and the required signing/eligibility setup are ready, connect the development iPhone to the Mac, build/run the supported app on that phone, open **Device Hub**, select the iPhone, then choose **Device → CarPlay Simulator**. Apple’s current iOS 27 workflow requires a connected physical iPhone. The owner’s previously reported iOS 26.7.1 still needs compatibility verification; an OS upgrade is not authorised by this guide.
3. **Widget:** review native WidgetKit rendering first, then add/test it in the CarPlay environment. Buttons/rendering do not themselves grant recording permission.

[Apple’s CarPlay Simulator instructions](https://developer.apple.com/documentation/carplay/testing-your-app-in-carplay-simulator) · [Apple’s widget testing guidance](https://developer.apple.com/documentation/widgetkit/adding-standby-and-carplay-support-to-your-widget).

This guide does not authorise installing tools, changing Apple accounts/paid enrollment, requesting entitlements or upgrading a phone. Actual vehicle/audio-route testing remains necessary. The working copy is `/Users/mauve/.codex/worktrees/car-capture-feasibility/MyBrainApp`; current [prototype evidence](</Users/mauve/.codex/worktrees/car-capture-feasibility/MyBrainApp/Documentation/CAR_VOICE_CAPTURE_REVIEW.md>) is available there.

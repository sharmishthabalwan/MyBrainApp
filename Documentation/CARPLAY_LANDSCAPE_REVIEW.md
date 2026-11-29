# Jot Car Preview · horizontal review

25 November 2026 · `codex/car-capture-feasibility` · **Ready for visual review**

The preview now opens horizontally, with a **5:3 canvas** in every state. The capture controls sit across the bottom. The widget keeps its shared square face inside the horizontal canvas.

**Review:** Does the shape feel right, and are the controls clear? These are real Simulator screenshots of a microphone-off demo. Spoken prompts are display copy; voice input and real note saving are not connected.

| Ready | Greeting |
| --- | --- |
| ![Ready](Images/CarPlayLandscape/Car-01-Ready.png) | ![Greeting](Images/CarPlayLandscape/Car-02-Greeting.png) |

| Listening — Discard, Pause, Stop | Paused — Resume |
| --- | --- |
| ![Listening controls](Images/CarPlayLandscape/Car-03-Recording.png) | ![Paused](Images/CarPlayLandscape/Car-04-Paused.png) |

| Discard requires confirmation | Stop immediately finishes the demo |
| --- | --- |
| ![Discard confirmation](Images/CarPlayLandscape/Car-05-Confirm-discard.png) | ![Demo saved](Images/CarPlayLandscape/Car-06-Demo-saved.png) |

| Confirmed discard | Shared widget face — tap starts demo |
| --- | --- |
| ![Discarded](Images/CarPlayLandscape/Car-07-Discarded.png) | ![Widget](Images/CarPlayLandscape/Car-08-Widget.png) |

## Try it

Open `/Users/mauve/.codex/worktrees/car-capture-feasibility/MyBrainApp/Prototypes/CarVoiceCapture/Native/JotCarPreview.xcodeproj`. Run **JotCarPreview** on **iPhone 18 Pro Max Simulator**, then open **Jot Car Preview**. Try capture → Pause → Resume → Discard → Keep recording → Stop; try confirmed Discard on another demo, then the Widget tab.

## Checks and limits

- Debug app/widget/test build and one complete UI journey passed on iOS 27.2 Simulator: **54 seconds**, eight screenshots. Each capture asserts the canvas ratio is 5:3 (tolerance 0.02) and the display image is landscape. Pause/Resume, immediate Stop, both Discard outcomes and widget URL return passed.
- Initial app-only screenshots cropped incorrectly. Full-display `XCUIScreen` captures resolved this; inspected listening, confirmation and widget images. Original test/export evidence remains under `/private/tmp/JotCarWideScreen.xcresult` and `/private/tmp/JotCarWideScreen.log`. Screenshots preserve native orientation metadata.
- The main app, data model, microphone permissions and signing accounts were not changed. Real CarPlay rendering/eligibility, actual voice capture, phone acceptance, largest text and VoiceOver remain unverified. No commit, merge or push.
- Layout uses Apple's documented [aspect-ratio behaviour](https://developer.apple.com/documentation/swiftui/view/aspectratio(_:contentmode:)) and [supported-orientations key](https://developer.apple.com/documentation/bundleresources/information-property-list/uisupportedinterfaceorientations). The actual car display remains controlled by Apple's CarPlay host.

## Mission map update

[Open the updated map](mission-map/index.html), then refresh if already open. Large coloured badges, four-step rings, stage bars and summary counts make progress visible. Gates mean **Scoped → Built → Checked → In app**, not time estimates or release acceptance. The landscape preview is checked but isolated.

JavaScript syntax, all 21 milestone selections, seven filters, three tabs and four branch cards passed a temporary DOM harness. Review-file links exist; no remote resources were added. Browser visual verification remains unavailable because the review browser blocks local-file URLs.

**Next checkpoint:** review this layout before connecting real audio/capability work. Other workstreams remain parked.

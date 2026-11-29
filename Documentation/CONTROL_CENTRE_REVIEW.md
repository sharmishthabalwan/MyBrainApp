# Control Centre · native review

25 November 2026 · **S2 works in the actual Simulator Control Centre.** This separate preview opens the ready recorder; the microphone stays off until Record is tapped. Direct-start/background recording is a later scope.

| Find it in Apple's controls gallery | Recorder opens even after the app was closed |
| --- | --- |
| ![Native gallery](Images/ControlCentre/Control-01-Gallery.png) | ![Cold launch](Images/ControlCentre/Control-04-Cold-launch.png) |

## Try it

Open `/private/tmp/MyBrainApp-ControlPreview-hsf7oekk/MyBrainApp.xcodeproj`, scheme **MyBrainApp**, then run **Jot Control Preview** on the iPhone 18 Pro Max Simulator. Swipe down from the top-right → **+ / Add Controls** → search **Jot** → choose **Open Jot recorder**. Close the gallery and tap its microphone button. The ready screen opens; tap Record separately.

The preview uses the earlier recorder UI. It has not yet been combined with the separate Pause/Resume/Save overlay. Your original Jot app/library was not replaced.

## What passed

- Debug app plus real WidgetKit ControlWidget extension build, targeting iOS 18.
- One final **41-second end-to-end Simulator journey** on iOS 27.2: native gallery discovery → add control → placed control tap → ready recorder; terminate app → control tap → ready recorder again. Both routes assert no active-recording/Stop control.
- Four raw full-display screenshots retained. [Placed control](Images/ControlCentre/Control-02-Installed.png) and [warm opening](Images/ControlCentre/Control-03-Ready-recorder.png) are additional evidence. Repeat tests added two copies of the same control to this disposable Simulator; the app exposes one control kind. You only need to add it once.
- Inspected gallery/control and cold-launch images. Initial exploratory checks found this OS opens its gallery directly from Add Controls; test setup was corrected to add a fresh control after Simulator reinstalls. The final complete journey passed. Earlier failed setup results are not counted as feature passes.

Evidence: `/private/tmp/JotControlColdFresh.xcresult`, `/private/tmp/JotControlColdFresh.log`. The earlier warm-only complete journey also passed in `/private/tmp/JotControlEndToEndFixed.xcresult`.

## Scope and remaining checks

The extension contains a stateless microphone button backed by S1's OpenIntent. The intent declarations are included in both targets; the app owns navigation/recording. No second recorder, database writer, App Group or microphone permission was added to the extension. It declares local-device authentication; locked-device behaviour is not established by this unlocked Simulator run.

Physical iPhone, lock-screen, Action Button assignment, real microphone, VoiceOver/large text and Release acceptance remain pending. No signing-team/account changes, dependencies, model downloads, commits, merges or pushes. Original App/Tests/project hashes are unchanged. This is not full CAP-10 direct recording acceptance.

Reproducible source: `Prototypes/ControlCentre/` in the existing `codex/voice-shortcuts-plan` checkout. Prepare S1, then run `add_control.py --s1-preview <S1 temporary copy>`; it refuses live projects and creates a new private copy. `CONTROL_COPY_INVENTORY.json` records provenance. The live model remains V6.

Apple contracts checked: [control creation and shared intent target membership](https://developer.apple.com/documentation/widgetkit/creating-controls-to-perform-actions-across-the-system), [ControlWidgetButton](https://developer.apple.com/documentation/widgetkit/controlwidgetbutton), [StaticControlConfiguration](https://developer.apple.com/documentation/widgetkit/staticcontrolconfiguration). The system gallery and tap path were tested, not an in-app control mock.

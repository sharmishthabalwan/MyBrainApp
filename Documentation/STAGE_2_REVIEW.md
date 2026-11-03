# Stage 2 — native iPhone screen review

Date: 1 November 2026. Status: ready for owner review. Scope authorized by the owner: build and review the native shell, then stop before durable storage.

## What to review

Open `MyBrainApp.xcodeproj`, select the `MyBrainApp` scheme and the installed iPhone 18 Pro simulator, and Run.

- **Library:** readable sample-note previews and prominent New Note action.
- **Detail:** original text, title, capture date, text selection and Edit action.
- **Editor:** optional title, multiline text with normal system editing/paste, Cancel and Preview. Preview is disabled for an empty body. Cancel with changed text asks whether to discard or keep editing; swipe dismissal is disabled while changed text is present.

The prominent preview notices are intentional: all notes exist in memory only and reset after app termination. The Preview action lets the owner explore the intended flow without suggesting a durable save has happened. Final Save behavior and search arrive in later checkpoints. Use synthetic text only.

## Technical choices

- Native SwiftUI; a single iPhone application target and a focused XCUITest target. No downloaded packages, cloud connections, microphone permissions, App Groups or Share Sheet extension yet.
- Separate app entry point, sample-note type, Library/Detail and Editor files. The temporary sample type is not the persistent model or sync contract.
- Xcode 27.2 (27B52), Swift 6.4.2, installed iOS 27.2 runtime. iPhone 18 Pro simulator ID: `04481929-BC7D-477C-9A3E-0B3CBD662062`.
- Provisional minimum iOS 18; owner reports iOS 26.7.1 on iPhone 15 Pro Max. Physical device, iOS 18 and iOS 26.7.1 have not been tested. The simulator device/runtime does not establish real-device compatibility.
- Provisional bundle identifier: `local.mybrainapp.preview`. Simulator build uses no developer team or provisioning. Final branding, icon, signing and bundle identifier remain later decisions.

## Verification

- Xcode project syntax checked with `plutil`: passed.
- iPhone simulator boot: passed.
- Debug simulator build: passed.
- Focused UI journey: **passed**, one test with zero failures on the final run. It covers opening a sample note, edit cancellation, keep-editing/discard, empty-body validation, creating a preview, multiline content, editing and reset after termination. Screenshots are captured as test attachments.
- Visual inspection: Library, Detail, empty Editor and populated Editor screenshots reviewed; no clipped controls or text observed in this tested configuration. Screenshots from run 2 show the same app source as the passing run 3 (only the test assertion changed).
- The first test exposed a discard-menu issue; replaced it with a standard alert that exposes Keep editing and Discard changes. The second run exposed a test cursor-position assumption; the final test compares the preview against the exact edited buffer instead of assuming insertion at the end.
- No durable save, recovery, search, Share Sheet capture, voice, sync, AI or physical-device claim is made at this checkpoint.
- Native editor/preview controls have accessibility labels and system fonts. Full VoiceOver, Dynamic Type, dark mode and wider device testing remain pending; this is not an accessibility acceptance claim.

Build/test commands are in [README.md](../README.md). Local generated build/test output is under `/private/tmp/MyBrainApp-Stage2-DerivedData` and `/private/tmp/MyBrainApp-Stage2-Review-v3.xcresult` and may be removed by the OS.

## Next review gate

Request screen/navigation changes now. Before checkpoint 3, approve the Core Data schema and the expanded CAP-09 extension storage/signing plan described in [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md). The newer PRD and roadmap edits from outside this task were preserved. No commit or push is authorized by this stage's request.

## Transcription research alongside this stage

Wispr describes its own Canto speech model, but no downloadable offline model was found in the reviewed official publication. Its dictation is cloud-based; the consumer app's free tier is separate from access to an embeddable model. Sources: [Canto research](https://wisprflow.ai/canto), [connection requirement](https://docs.wisprflow.ai/articles/4048537120-what-to-expect-from-flow-accuracy-and-known-limitations), [pricing](https://wisprflow.ai/pricing).

Parakeet v3 is available for commercial/noncommercial use under CC BY 4.0, with attribution obligations and no per-minute model-service bill when running locally. This does not establish iPhone accuracy, memory or battery performance. Source: [NVIDIA model card](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3). Apple on-device speech and Parakeet remain candidates for a later real-device comparison; no model download, integration or final engine choice was made here.

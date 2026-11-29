# Photo selection · visual review

25 November 2026 · **Ready for review in the separate Jot Media Preview app.** Your main app and existing notes are untouched. This checkpoint stops before production integration.

## What you can try

Tap **+ → Add photos**, select photos, review their order, remove unwanted unsaved photos, then **Save**. Reopen the note after restarting the app. The gear opens limits: **10 photos per note** and **60 seconds per video** by default. Changing limits persists; lowering them keeps every already-saved photo. Video capture/playback is a future checkpoint.

## Screenshots

Real full-display Simulator captures, using `XCUIScreen.main.screenshot()`. Colour tiles are disposable synthetic photos.

| 1. Apple’s private photo picker | 2. Selected photos ready to save |
| --- | --- |
| ![Native picker](Images/MediaPhotoPreviewFullDisplay/Photos-08-Native-picker.png) | ![Transferred selection](Images/MediaPhotoPreviewFullDisplay/Photos-09-Native-selection-loaded.png) |

The native picker journey selected and saved **two** synthetic PNGs. The separate ten-photo journey seeds a draft through the test harness and exercises the same save/storage path.

| 3. Ten-photo draft | 4. Configurable limits | 5. Saved photos survive lower limits and restart |
| --- | --- | --- |
| ![Ten photos](Images/MediaPhotoPreviewFullDisplay/Photos-02-Ten-selected-in-order.png) | ![Settings](Images/MediaPhotoPreviewFullDisplay/Photos-04-Configurable-settings.png) | ![Retained ten photos](Images/MediaPhotoPreviewFullDisplay/Photos-05-Retained-after-lowering.png) |

Additional checks: [remove an unsaved photo](Images/MediaPhotoPreviewFullDisplay/Photos-06-Remove-unsaved-photo.png), [excess selection keeps the draft](Images/MediaPhotoPreviewFullDisplay/Photos-07-Excess-keeps-draft.png), [saved card](Images/MediaPhotoPreviewFullDisplay/Photos-03-Saved-card.png), [empty library](Images/MediaPhotoPreviewFullDisplay/Photos-01-Empty-library.png).

## Verification

- **Four focused Simulator journeys passed together, zero failures:** native picker transfer/save; ten-photo save/relaunch and persisted limits; remove/cancel; excessive draft and invalid settings retain previous data. A separate numeric-settings editing UI test also passed earlier (five distinct cases across runs).
- **22 native storage/settings checks**, separate-process interrupted-save recovery and **iOS 18 source type-check passed**. These cover exact supplied bytes, stable IDs/order, clean export/restore, default rejection of an 11th photo, configurable limits and native 60/61-second video validation. Validation is not video storage/player support.
- Picker access is limited to selected items; no broad Photos-library request was added. The preview stores the representation supplied by the picker, without claiming it is the camera-original representation.

## Remaining limits

This preview is separate from All/Areas/pins, Share Sheet, backup controls and live Markdown reconciliation. No Core Data/model activation or migration occurred. Real iPhone, HEIC/JPEG provider transfers, large-photo/cloud-only failure behaviour, airplane-mode acceptance and accessibility/device coverage remain unverified. Partial asynchronous picker failure retains pending selections for retry in code, but was not fault-injected through the system picker in these UI journeys.

The clipped home heading is fixed using the native inline navigation title. A focused ten-photo save/relaunch/settings journey passed again (36 seconds); its five captures replace the earlier heading screenshots. Native-picker/removal/error screenshots retain their earlier passing-run evidence. This is not a full accessibility audit. Existing saved-photo editing/deletion and video capture/player UI are not included. No commit, push or merge.

## Engineering evidence

- Branch: `codex/media-capture-plan`; reusable overlay: [iOS prototype](../Prototypes/MediaCapture/iOS/README.md).
- Isolated copy: `/private/tmp/MyBrainApp-MediaPreview-dg3gj6gx`; `MEDIA_COPY_INVENTORY.json` records source-copy and overlay hashes. The replaced entry point exists only inside this copy; it never constructs the main library store.
- Bundle: `local.mybrainapp.mediaharness`; dedicated iPhone 18 Pro Simulator: `0517F48B-2863-44AA-B50C-87BB1F55F06C` (iOS 27.2).
- Heading-fix result/log: `/private/tmp/JotMediaHeading.xcresult`, `/private/tmp/JotMediaHeading.log`. Uses [Apple’s inline title mode](https://developer.apple.com/documentation/swiftui/view/navigationbartitledisplaymode(_:)).
- Passing UI result/log: `/private/tmp/JotMediaFullDisplay.xcresult`, `/private/tmp/JotMediaFullDisplay.log`.
- Earlier settings result: `/private/tmp/JotMediaNativeSettings.xcresult`; native checks: `/private/tmp/MediaSettingsFocusedChecks.log`.
- Full-display attachments: [retained screenshots](Images/MediaPhotoPreviewFullDisplay/); raw exported attachment manifest: `/private/tmp/JotMediaFullDisplayEvidence/manifest.json`.

**Review before the next milestone:** approve the photo flow/limits, then separately review how attachments connect to the main library and portable exports. Simulator runtime has been released for the other app work.

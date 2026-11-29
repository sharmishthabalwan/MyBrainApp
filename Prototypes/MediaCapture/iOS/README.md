# Isolated photo-preview app

24 November 2026 · Native Photos picker, ordered draft preview/removal, photo save/read-only detail and persistent configurable limits are implemented as a reusable overlay. This is deliberately separate from the production All/Areas library; no active Core Data version or source app file is changed.

## Reproduce the temporary copy

```sh
python3 Prototypes/MediaCapture/iOS/prepare_preview.py --source '/absolute/path/to/current/MyBrainApp'
```

Use the returned directory explicitly. It copies the current source App/Tests/project read-only, changes bundle/App Group prefixes to `local.mybrainapp.mediaharness`, adds only the media foundation/overlay files and test, and replaces the entry point in that temporary copy with `MediaPreviewRoot`. The preview never constructs LibraryStore or opens Core Data. `MEDIA_COPY_INVENTORY.json` retains source and overlay hashes. Do not use this branch’s older committed app as an integration baseline.

Current retained copy: `/private/tmp/MyBrainApp-MediaPreview-dg3gj6gx`. Dedicated device: Jot Media Review, `0517F48B-2863-44AA-B50C-87BB1F55F06C`. No user/default Simulator was erased or changed. Xcode 27’s DeviceHub is installed at `/Applications/Xcode.app/Contents/Applications/DeviceHub.app`; lack of legacy Simulator.app is not a missing-tool diagnosis.

`MediaSettingsStore` persists validated count/duration preferences. Invalid or corrupt settings do not silently reset. Video duration is labelled as preparation for the future importer; video capture/player UI is not present. Draft imports preserve order independently of asynchronous completion; save/cancel are disabled during active preparation. Failed complete-batch loading retains the text and pending selections for retry. New changes to a failed draft get a new transaction ID without deleting retained staged originals.

## Verified checkpoint · 25 November 2026

[Visual owner review](../../../Documentation/MEDIA_PHOTO_UI_REVIEW.md) contains nine real full-display screenshots from the final passing batch.

- Four focused Simulator journeys passed together (zero failures): native two-photo picker transfer/save, ten-photo fixture save/relaunch/settings, unsaved removal/cancel, and excessive draft/invalid settings retention. Separate numeric settings editing also passed earlier.
- Final result/log: `/private/tmp/JotMediaFullDisplay.xcresult`, `/private/tmp/JotMediaFullDisplay.log`. Earlier numeric case: `/private/tmp/JotMediaNativeSettings.xcresult`.
- Foundation/settings: 22 native checks, separate-process interruption recovery and iOS 18 foundation source type-check pass in `/private/tmp/MediaSettingsFocusedChecks.log`.
- Ten-photo UI drafts use test-only synthetic fixture arguments, not ten picker transfers. Native picker selection/transfer/save was separately exercised with two synthetic PNGs. No broad Photos-library permission request is added.
- The full-screen saved-card capture shows the large navigation title clipped; this remains a preview presentation finding. The other original launch/selector failures were corrected before the final passing batch; historical logs are retained separately.

Real-device Photos/HEIC/large-image/provider behaviour, media integration into the active app/Areas/pins, schema migration and video capture remain later checkpoints. No commit or push.

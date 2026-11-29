# Media storage foundation · review

23 November 2026 · Implemented in the isolated `codex/media-capture-plan` branch. The active iPhone app/library is untouched.

| Your requirement | Verified result |
| --- | --- |
| 10 photos per note by default | Ten ordered originals save, reopen and restore with identical bytes and IDs. An 11th is rejected under the default. |
| Configurable limits | Shared configuration accepts 11 photos when raised; video duration defaults to 60 seconds and changes correctly. |
| Lower settings safely | Existing ten-photo notes remain intact and editable; complete export/restore still includes all photos. Excess new additions are blocked. |
| Interrupted multi-photo save | Retry preserves the complete batch, stable IDs and order; no partial note is reported saved. |
| Short videos | Actual synthetic H.264 MOV: 60 seconds accepted; 61 rejected by default and accepted after raising the limit. This validates import boundaries, not video storage/player UI. |

**Passed:** 20 native checks, a separate-process abrupt-termination/recovery check and iOS 18 source type-check.

[Actual generated ten-photo output](Examples/MediaFoundation/README.md) shows original file sizes/hashes. This is a data review; no new app screens exist to screenshot or test yet.

Next proposed checkpoint: integrate the photo storage adapter and reviewed Settings/Photos-picker screens in a disposable app copy, with real Simulator screenshots. No broad Photos access, live schema activation, Share Sheet expansion or production-library connection was performed. Actual HEIC/JPEG/large-photo/device/provider behaviour remains untested.

[Technical boundaries and rerun instructions](../Prototypes/MediaCapture/README.md).

25 November update: the next isolated photo UI checkpoint is now implemented and verified; see [visual photo review](MEDIA_PHOTO_UI_REVIEW.md). The original foundation results above remain historical.

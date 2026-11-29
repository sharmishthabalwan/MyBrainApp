# Photo/video capture · design and acceptance proposal

23 November 2026 · Documentation only. Branch `codex/media-capture-plan` starts at committed HEAD; the source checkout has newer uncommitted V6, backup and vault work. Current source documents were read without editing them. Do not use this branch’s older application/model as the integration baseline.

Owner revision: the default is **10 photos per note**, and **60 seconds per video**; both are configurable app settings. The earlier one-photo/single-photo-checkpoint recommendation is superseded. This is still documentation, not implementation.

## Scope and sequencing

PRD IMG-01 is P1 after the M2 recovery gate; CAP-09’s P0 text/URL behaviour remains intact. The owner also requires Mac additions of photos, videos and audio. This proposal covers iPhone photo/video import, not a Mac-app decision or cancellation of two-way Obsidian. Areas/pins and optional titles apply. No AI/OCR, camera capture, rich-text editor, audio refactor or deletion policy is introduced.

The unimplemented `IMAGE_PASTE_PROPOSAL.md` proposed PNG/JPEG, 10 MiB, 16 MP and a Core Data binary asset. This proposal explicitly recommends HEIC/48 MP/32 MiB and a file vault suitable for videos. Those are changes for review, not an approved schema decision.

## Native capture and viewing

| Route | Proposed approach | Boundary |
| --- | --- | --- |
| First picker | SwiftUI PhotosPicker multiselection, ordered results, current representation; custom file-transfer model | Only selected files, no broad Photos-library permission. Do not persist a decoded SwiftUI Image as the original. |
| Share Sheet | Extend existing App Group inbox with a validated photo batch and supplied text/URL | Separate checkpoint; success after durable staging, never after thumbnail generation alone. |
| Image paste | User-initiated native paste/item provider and same validator | No polling; preserve mixed text/image completely or leave draft unchanged. Video paste deferred. |
| Offline detail | Bounded Image I/O preview; local AVKit VideoPlayer | Preview failure never deletes/hides the original; show attachment and retry. |

Apple’s [PhotosPicker reference](https://developer.apple.com/documentation/photosui/photospicker) says its Image transfer path only supports PNG/JPEG, so HEIC/video need an appropriate file representation. The [picker guide](https://developer.apple.com/documentation/photokit/selecting-photos-and-videos-in-ios) describes selection-only access and cloud materialisation. [`current`](https://developer.apple.com/documentation/photosui/phpickerconfiguration-swift.struct/assetrepresentationmode/current) avoids transcoding where possible; it does not guarantee an unedited camera resource. Record exact supplied bytes/type/filename/hash as capture provenance.

Copy a provider’s temporary file into owned staging before its callback ends, as required by [`loadFileRepresentation`](https://developer.apple.com/documentation/foundation/nsitemprovider/loadfilerepresentation(fortypeidentifier:completionhandler:)). Stream/cancel large copies; do not allocate an entire video as Data. Cloud-only input shows Loading/retry/cancel and cannot report Saved before local commit. Camera access or saving back into Photos would need separate review.

## Proposed limits

- Photos: default `maximumPhotosPerNote = 10`, counting existing committed plus pending draft photos together; optional title/text, including photo-only notes. Multiphoto import and ordered attachment references are part of the first photo checkpoint, not deferred. Video count and mixed photo/video note/selection semantics are not approved here; do not interpret the photo setting as a video-count allowance.
- Images: JPEG/PNG/HEIC, ≤32 MiB, ≤50 million pixels (48 MP-class), longest side ≤8,192. Inspect metadata before full decode. Reject corrupt dimensions/decompression hazards. Live Photos, RAW, GIF/APNG/multiframe inputs are unsupported until their resources can be deliberately preserved; no silent still-image substitution.
- Videos: MOV/MP4, supported H.264/HEVC tracks, finite positive duration up to the configurable `maximumVideoDurationSeconds` (default 60 seconds per video), ≤128 MiB, longest side ≤4,096, pixel count ≤4,096×2,160, ≤60 fps. Inspect real tracks/playability, not extension alone; reject protected/unsupported input. No silent trimming, downscaling or transcoding. HDR/orientation fidelity requires device testing.
- The two configurable defaults above are owner-selected product limits. Byte/pixel/codec bounds here are separate proposed engineering safety ceilings, not Apple limits or agreed maximum settings values. Their supported ranges and aggregate staging/storage budgets must be benchmarked and reviewed before implementation; no arbitrary configurable upper bound is treated as approved. Validation failure retains the draft. One preview job at a time; a 512-pixel card cache and bounded detail decode. Originals are immutable; previews are rebuildable.

## One validated configuration for all routes

Persist the photos-per-note and video-duration settings in one validated media configuration. Picker/editor, new/imported files, paste/Share Sheet staging and final repository save consume the same current rules; no independently hard-coded “10” or “60”. A later native Settings screen exposes the values within supported, reviewed safety bounds. Settings UI and its supported ranges require the normal implementation review; neither exists now.

PhotosPicker’s adjustable `maxSelectionCount` is the remaining photo capacity for the current note, with ordered selection enabled. If capacity is zero or negative, disable Add photos and explain the limit; never pass zero as an accidental unlimited selection. Revalidate at final save because configuration/draft contents can change while providers load. Retain the original text and intended draft batch if an item is unavailable, exceeds a limit or fails asynchronously. No silent truncation, dropping the last items or committing a partial chosen batch as a successful complete save. A user may retry or remove an unsaved selection deliberately; committed-original deletion is still outside this plan.

Assign stable attachment IDs when a batch enters owned staging, persist its selected order and transaction identity, and preserve these through retry/relaunch. Do not order by provider callback completion. Validate per-file limits plus measured aggregate byte/disk/memory budgets with bounded concurrent copying/decoding; allowing 10 photos does not authorise unbounded resource usage.

A changed setting controls new additions, not historical validity. Lowering the photo count below an existing note’s count keeps every saved photo, ordinary text/Area/pin editing and full export/restore available; block excess new photos clearly. Lowering video duration keeps existing longer videos unchanged and blocks only new over-limit video imports. Existing pending selections are revalidated without destruction and may be retried/adjusted. Raising either value must stay within the separately reviewed safety envelope.

Export validates completeness/integrity and the archive format’s own safety budgets, not the current capture settings: it must not omit older attachments that exceed newly lowered settings. Clean restore likewise preserves valid historical media; new external additions through later live-vault reconciliation use the active capture configuration. Portable format limits and resource ceilings remain distinct from per-user capture preferences.

Use [Image I/O thumbnails](https://developer.apple.com/documentation/imageio/cgimagesourcecreatethumbnailatindex(_:_:_:)), [AVAssetImageGenerator](https://developer.apple.com/documentation/avfoundation/avassetimagegenerator) video posters, [asynchronous AVAsset property loading](https://developer.apple.com/documentation/avfoundation/loading-media-data-asynchronously), and local [VideoPlayer](https://developer.apple.com/documentation/avkit/videoplayer). API documentation checked 23 November; no SDK compile or benchmark performed in this planning checkpoint.

## Storage and migration proposal

Add an optional ordered note→attachment relationship and record: asset UUID, note UUID, kind, representation UTI/MIME, supplied filename, relative vault path, bytes/hash, import timestamp, provenance, dimensions, optional duration/codec and ordering. Keep existing AudioAsset/recording/transcript ownership intact. Never use supplied filenames as filesystem paths.

Private immutable originals: `Media/<asset UUID>/<asset UUID>.<validated extension>`; Core Data holds metadata/references rather than video bytes. Choose a new model version from the actual integrated model then—do not reuse the deferred priority/urgency V7 plan or activate a model from this older branch. Existing note/audio/transcript IDs, source text, dates, revisions, Areas and pins must survive unchanged.

Transaction: owned ordered batch + capture fingerprint → count/configuration and aggregate validation/hash for every selected file → flush all immutable originals → commit note/all attachments/order/Areas in one repository transaction → Saved. The file/database boundary needs a durable import journal distinguishing incomplete staging, published original, metadata commit and acknowledgement. On failure/restart retain the text, selected batch and stable IDs/order for retry; avoid false Saved state, partial-batch success or duplicate notes/assets. Cancel may discard only its own uncommitted staging; no committed originals or unknown files. Replacement/removal/garbage collection remain deferred.

Share transactions use stable capture IDs, ordered attachment IDs and per-file hashes for the whole supported photo batch, checked against the shared configuration. Replayed Save/import yields one note; intentional independent sharing is a new capture. Thumbnail work is optional in the extension. Cross-process concurrency and termination need proof before expanding activation rules.

## Backup, desktop and latest-edit integration

Propose a reviewed new snapshot-format version with ordered attachment IDs, relative originals and metadata/hashes. Preserve the existing v1 reader; older readers clearly reject the new format. Full export copies original bytes plus relative Markdown links; fresh restore validates paths/hashes and rebuilds previews. Re-evaluate existing per-file/aggregate backup limits for 128 MiB video—do not bypass them silently. A thumbnail-only bundle is not a full backup.

Current live-vault pilot is text-only: exclude/report media-bearing notes without rewriting them. Later Mac/Obsidian import must validate relative paths and stage originals into Jot, reject symlinks/escapes, preserve immutable IDs/hash history and treat missing placeholders as unavailable, not deleted. Attachment files appearing on Mac do not prove Jot ingestion; require actual Mac↔iPhone tests. Native Mac parity is still a later decision.

Latest-edit wins for the whole note, including ordered attachment references. No conflict-choice screens. Privately retained old versions retain their original assets; no independent media sync writer, deletion propagation or purge policy. Journal/backup owners must review those references before real-note use. Embedded location/other metadata remains in the original; disclose this when exporting outside the chosen destination rather than silently changing stored source bytes. AI/MCP is separate and opt-in.

## Review checkpoints

| Checkpoint | Deliverable and dependencies |
| --- | --- |
| A. Isolated image storage/restore | Owner reviews safety budgets/schema/file policy; synthetic 10-photo note, shared configuration and setting changes, candidate migration, atomic batch import/replay, portable format and clean restore; no live UI. Stop for review. |
| B. Multiphoto picker/viewing | A passes; select up to configured remaining capacity → optional text/title/Areas/pin → Save → ordered card/detail previews. Native partial-loading/cancel/error, offline relaunch, accessibility and actual Simulator screenshots; Settings controls reviewed alongside. |
| C. Image Share Sheet/paste | Reviewed activation/inbox design; supported photo batch within the shared note limit, supplied text/URL, termination/replay/concurrency and complete mixed-payload preservation. |
| D. Short videos | Reviewed limits/transfer budgets; same durable path, poster/player, configurable per-video duration checks, generated MOV/MP4 restore and real-device playback/memory/thermal checks; video-count/mixed-media scope stays explicit rather than inferred from photo limits. |
| E. Desktop/live-vault media | Latest-edit journal integration, protected media ownership/retention and backup inclusion; actual Obsidian↔iPhone/provider tests before claiming desktop parity. |

## Acceptance cases — planned, not passed

| Test | Required result |
| --- | --- |
| 1 and 10 JPEG/PNG/HEIC photos, rotated/colour-profiled/24–48 MP | Every original hash/filename/type/orientation, stable attachment ID and selected order survive one save, text/Area/pin edit, relaunch and clean restore; bounded previews. |
| Configurable count/duration and boundary changes | Defaults 10 photos per note / 60 seconds per video; changed settings reach picker/editor/Share Sheet/import/save consistently. Test at-limit/over-limit, already-attached photos plus draft selections and changes while loading. Lowering settings preserves saved media and complete export/restore. |
| Ordered async batch and aggregate budgets | Out-of-order provider completions retain selection order. One unavailable/failed/excess item never silently drops or partially commits the batch; draft remains retryable. Aggregate overflow fails clearly without unbounded allocation or lost input. |
| MOV/MP4, H.264/HEVC, portrait/landscape/audio/HDR | Exact bytes survive; offline play/pause/seek/audio work on claimed devices; unsupported tracks rejected. |
| Media-only and mixed text/URL/media | Valid untitled note and useful ordered photo preview; complete input or unchanged draft, never partial capture. Mixed text plus photos is covered; mixed photo/video scope is not invented. |
| Corrupt/unsupported/over-limit/decompression-risk input | Clear error, no Saved, unchanged draft; no full decode before limits. |
| Cancel, cloud-only/no network, permission restrictions | No phantom note; retry/unavailable state; normal local text/voice capture remains usable. |
| Disk full; crash at staging/file/database/ack boundaries | Recover one durable capture or retryable input; no broken reference, duplicate, source deletion or false Saved. |
| App/extension concurrency and transaction replay | One note per capture ID with the full intended photo batch; correct ownership/order/hashes, earlier captures intact. |
| V6→candidate model→restart | Existing IDs/content/date/revision/Areas/pins/audio/transcript hashes unchanged; empty new relationship on old notes. |
| Export→fresh store; corrupt/missing/escaping asset | All 10 originals have identical bytes/IDs/ownership/order, including after capture settings are lowered; reject bad bundles without replacing active library. |
| Latest edit/retained history/undownloaded media | Automatic winner; old originals recoverable; no deletion from temporary absence. |
| Accessibility/performance | VoiceOver, large text, contrast, focus, loading/cancel/playback controls; real-phone memory/latency measured separately. |

## Verification of this planning track

Read current shared instructions, README/roadmap, draft PRD, previous image-paste proposal and current audio/backup/latest-edit boundaries. Checked primary Apple references and Markdown links. Only the two new planning files changed in this worktree. No source/project/model/permission/account/dependency changes, new media fixture, build/runtime/device test, commit or push. The owner’s latest count/configurability requirements replace the original one-photo recommendation. Only these two planning documents were revised; no code/schema/settings UI or source checkout change. Approval of A is the next implementation gate.

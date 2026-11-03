# Image paste — smallest useful attachment proposal

Date: 1 November 2026. Status: requested capability, design for review; not implemented. Current notes store plain text and URL text only. The editor says so explicitly. No image is stored by the current app, and copying an image does not establish capture support.

## Recommendation

Finish Stage 3B text/URL sharing first. Then add **one PNG or JPEG attachment per note**, with optional text and optional title. Show the attachment separately below the text, with an offline detail view. Do not build a rich-text document or pretend an image can be saved in a String. Preserve the exact representation bytes supplied by the clipboard; do not promise access to the camera original when the copying app only supplies a converted representation.

The PRD currently sequences IMG-01 after M2 recovery proof. Bringing image paste forward is a scope change: an early prototype may use synthetic images, but dependable acceptance still needs portable attachment export/restore verification. The owner must choose whether to accelerate that recovery work or retain the current sequencing. Text/URL Share Sheet capture remains the next planned P0 milestone.

## Proposed attachment storage

Create a new Core Data model version after the model actually shipped at that point (V3 if Stage 3B first introduces V2). Add optional inverse relationships `StoredNote.imageAsset` ↔ `ImageAsset.note`, and an ImageAsset entity with stable UUID, original representation bytes (Binary Data with Core Data-managed external storage allowed), media type, supplied filename if available, byte count, SHA-256 and creation date. No filesystem paths or encoded images inside note text. Let Core Data manage its binary storage; portable exports must read the asset through the model, not copy internal database sidecars.

Save note and asset metadata/data in one repository transaction and confirm success only after commit. Failed save keeps text and the pending image for retry. Preserve committed assets when editing text. Do not add Remove/Replace image until retention/cancel behavior is explicitly reviewed; initial scope is one image on creation with later text/title editing. Image-only notes are valid, so the reviewed validation/snapshot rules must change from “nonempty body” to “text or a valid attachment”. Existing text notes migrate without an asset and remain byte-for-byte unchanged.

Start with PNG/JPEG only, maximum 10 MiB encoded data, maximum 16 million pixels and maximum dimension 8,192 pixels. Inspect dimensions before full decoding; create bounded thumbnails off the main UI thread. Reject corrupt/oversized/multiple-image/unsupported input with a clear message and leave the current draft unchanged. No silent stripping of the image, conversion to an object-replacement character, or conversion to a URL-only note. If mixed image/text paste cannot preserve both, explain and leave the draft intact rather than partially accepting it.

Use a user-initiated native paste action/item providers. No clipboard polling, automatic clipboard reads at launch, Photos-library permission or cloud service. Integration may require a small UIKit text-view adapter to receive image payloads while preserving native text/link paste and focus/selection. Verify that approach against the installed SDK before implementation; do not replace the editor merely to display an unsupported image. Keep all current accessibility and save/error behavior.

## Acceptance and recovery

- Exact supplied image-byte checksum survives save, text edit, app termination/relaunch and device restart; verify image-only and mixed text/image notes.
- Cancel, empty/unsupported/multiple/large input, injected save failure/retry and interrupted transactions create no broken note or false Saved indication; earlier text notes remain intact.
- Existing model fixture migrates without changed IDs, text, dates or revisions. Verify missing/corrupt attachment handling explicitly; do not silently hide saved notes.
- A versioned portable Markdown/JSON + original-image bundle can be exported and restored into a clean test store with identical IDs, relationships and image checksum. Until this exists, label the image build a prototype and use synthetic images only; do not mark IMG-01 dependable acceptance complete.
- Rerun native paste, body-focus, title selection, Dynamic Type/VoiceOver and failure-recovery checks. Measure thumbnail/paste work on the actual iPhone before attributing simulator slowness to the app.

## Decision requested after Stage 3B review

Approve this limited attachment schema and recovery work when image paste becomes the next increment, or change the desired scope/sequencing. A general instruction to proceed is not approval to mutate the attachment model or downgrade the existing recovery gate. No database, attachment, permission, entitlement or retention change has been made by this proposal.

Review requirement: [AGENTS.md](../AGENTS.md), “Present a plan and obtain review before ... data model/migration changes ... permission changes”. Relevant product gate: PRD IMG-01, section 4.11. Reference: [Apple item providers](https://developer.apple.com/documentation/foundation/nsitemprovider).

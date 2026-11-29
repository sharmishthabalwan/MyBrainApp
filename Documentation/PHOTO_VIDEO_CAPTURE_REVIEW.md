# Photo and video capture · review

23 November 2026 · **Plan only**, independent of the active sync/recovery implementation.

Owner update: allow **10 photos per note by default**, then short videos of **up to 60 seconds each by default**. Both limits are configurable app settings. This supersedes the earlier one-photo recommendation. Add optional text, a title, Areas and a pin. Keep the exact supplied file locally; generate a separate preview for the card and note.

| First photo checkpoint | Following video checkpoint |
| --- | --- |
| JPEG, PNG, HEIC; up to the configured photos-per-note limit | MOV/MP4 with supported H.264/HEVC |
| Up to 32 MiB / 48 megapixels | Default 60 seconds per video; proposed 128 MiB / 4K safety caps |
| Picker, then Share Sheet/paste | Picker, then Share Sheet after recovery tests |

The 10-photo and 60-second defaults reflect your decision; byte/pixel/codec safety caps are still proposals, not tested capabilities. Live Photos, RAW, animated images and camera capture remain later increments. Video count and mixed photo/video selection still need a defined scope; 10 photos is not a 10-video allowance. Unsupported input leaves your draft intact; no silent conversion.

Use Apple’s picker without broad Photos access. Cloud-only media may need downloading before capture; already-downloaded files must work offline. “Original” means the file supplied by the picker/sharing app, not an unverified camera original.

Lowering either setting never deletes or truncates saved media. Excess new additions show a clear message and keep your draft. Before dependable use, prove 10-photo save/restart and full backup/clean restore with identical original bytes and order. Implemented screens will have real Simulator screenshots; there is no new UI yet.

Mac media additions remain required in the desktop plan. The current text-only Obsidian pilot must not rewrite media notes. Latest-edit wins stays automatic; replaced versions and their media remain recoverable.

**Recommended next approval:** isolated 10-photo storage/migration, configurable-limit validation and restore tests with synthetic files before touching the live model. No app, permission, dependency, account, commit or push changed here.

[Design, dependencies and acceptance tests](PHOTO_VIDEO_CAPTURE_DESIGN.md).

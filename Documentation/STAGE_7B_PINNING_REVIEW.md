# Pin notes · visual review

19 November 2026. Real Simulator captures with disposable notes.

Follow-up: the [editing and pin-placement refinement](INLINE_EDITING_REVIEW.md) supersedes the button positions and date ordering shown here.

| 1. Open a note and tap **Pin** | 2. It stays first after relaunch |
| --- | --- |
| ![Pin button on Weekend plan](Images/Stage7B/Pinning-01-Pin-a-note.png) | ![Pinned Weekend plan first after relaunch](Images/Stage7B/Pinning-03-After-relaunch.png) |
| **3. Search still shows matching notes** | **4. Tap Unpin to remove the pin** |
| ![Coffee search shows only Coffee list](Images/Stage7B/Pinning-04-Search-respects-query.png) | ![Unpin button on Weekend plan](Images/Stage7B/Pinning-05-Unpin-a-note.png) |
| **5. Normal date order returns** | **Checks passed** |
| ![Coffee list first after unpinning Weekend plan](Images/Stage7B/Pinning-06-Date-order-restored.png) | **53 unit tests, 3 focused UI tests and the Release Simulator build passed.** Real iPhone checks remain pending. |

Latest/Oldest sort applies within each pin group on All. Search and Area/type filters still apply. Area lists keep their date order.

The V6 upgrade preserves existing notes, Area assignments, transcripts and original audio. Tests cover migration from V1–V5, saved pin/unpin state, failed writes and text editing while pinned.

Test evidence is in `/private/tmp/MyBrainApp-TranscriptionHarness-6k1uq7yu/Pinning.xcresult`, with `test.log` and `release.log` beside it. Screenshots are preserved in this review’s Images folder. Changes are local.

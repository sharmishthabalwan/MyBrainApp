# Edit, pin and file · visual review

19 November 2026 · Real Simulator screenshots, disposable notes.

| Tap the title or body to edit | Tap Areas to pick bubbles |
| --- | --- |
| ![Tap-to-edit with an outline pin at top right](Images/InlineEditing/Inline-01-Tap-to-edit.png) | ![Inline Area choices and filled pin at top right](Images/InlineEditing/Inline-02-Area-bubbles-and-pin.png) |

**Back saves your edits.** A failed save keeps the draft open and offers Retry. The outline pin means unpinned; the filled pin means pinned. No separate Edit or Save button is needed for existing notes.

![Pinned card above the regular notes, with its Work bubble](Images/InlineEditing/Inline-03-Pinned-group-and-area-card.png)

**Pinned notes stay together at the top.** Each group defaults to latest edited first. The optional Oldest first sort still works within each group. Area bubbles appear only when assigned; home cards never show Unsorted. The future burger menu remains parked.

Try: edit a saved note → Back → reopen; toggle its pin; tap Areas and choose a bubble; return to All and restart the app.

**Passed:** 57 unit/integration tests, seven focused Simulator journeys, and the Release Simulator build. Checks cover failed-save draft retention/retry, reopen persistence, original text preservation, latest-edit ordering, search, Area filing/removal, pin/unpin, paste, optional titles and links opening Safari. The first URL check matched a native Link's empty value instead of its label; its corrected assertion passed on rerun. No app change was needed for that assertion.

Evidence: `/private/tmp/MyBrainApp-TranscriptionHarness-w3mtt3ri/Inline.xcresult`, `Reading.xcresult` and `Visual.xcresult`; logs beside them. Release log: `/private/tmp/JotInlineRelease.log`. Tests used a separate app/library. No physical-phone or full accessibility acceptance is claimed. Unsaved edits are not guaranteed to survive force-quitting before Back.

The existing V6 model is unchanged. Changes remain local and uncommitted. In parallel, the agent prepared [priority and urgency](STAGE_7C_PRIORITY_URGENCY_PLAN.md); its proposed storage upgrade needs review before implementation.

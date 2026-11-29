# Stage 7A · Manual filing in Areas

13 November 2026. The owner approved the [Areas plan](STAGE_7A_AREAS_PLAN.md) and its V5 database update.

Open a saved note and choose **Edit Areas**. Select one or more rows and save. Each selected Area shows the note and its count. Clear every selection to return it to **Unsorted**. All can filter by several Areas at once and narrow those results by search and note type.

The first V5 launch imports the existing Area IDs, names, colors and order. An explicitly empty list stays empty. The import and its completion marker are saved together. A failed import offers retry in Areas and the library stays available. Renaming and recoloring preserve assignments. Deleting an Area removes its assignments in the same transaction and keeps the notes.

## Verification

- All 49 unit tests passed in the final storage and workflow run. Migration from V1 through V4 preserved note data. The V4 fixture included a text note, exact original audio bytes and a searchable saved transcript.
- The manual filing UI test passed after relaunch, including both Area grids, search combined with Area and type filters, cancelling edits and returning the note to Unsorted. The existing filter and persistent sort UI test also passed. Area creation and relaunch passed in the preceding run.
- The Release Simulator build passed with the final Area names on note cards. The focused UI run preceded that card label adjustment.
- Initial UI runs exposed picker hit targets and an overlapping filter action at the shorter sheet height. The picker now uses full-width rows, and the filter sheet opens at full height. The migration fixture also needed correction to use the note versions actually written by the app.

Tests used disposable libraries in an isolated Simulator app. Logs and result bundles are in `/private/tmp/MyBrain-7A-w5vqyauk`.

## Try it

1. Create a disposable note and open it. Tap **Edit Areas**, select Work and Fitness, and save.
2. Open both Areas and confirm that each contains the note. Relaunch and repeat.
3. On All, search for a word from the note and apply the Work and Shopping filters. The Work match should appear. Select the Voice type to hide a text note.
4. Reopen the note, clear both assignments and save. Find it in Unsorted.

Manual tags and pinning remain separate roadmap items. Phone acceptance remains pending.

## Card label follow-up · 14 November 2026

Note cards display assigned Area names and include them in their accessibility value. **Open notes** has a larger tap target, and the swipe gesture is attached to the Area background. A Debug compiler timeout was resolved by extracting the Area list view. A subsequent UI run exposed an intermittent Open notes tap before the hit-target adjustment.

The final focused Simulator test passed. It checked both Area names on cards after relaunch, combined search and filters, cancellation, and the Unsorted card label after clearing assignments. See `/private/tmp/MyBrain-7A-w5vqyauk/CardLabelsFinal.xcresult`. This follow-up used the Debug Simulator build.

# Stage 7A proposal · File saved notes in Areas

12 November 2026

Jot already creates, renames and colors Areas. All notes currently appear under Unsorted. This checkpoint delivers manual filing for saved text, links and recordings under ORG-01 and the Area portion of ORG-04. A note can belong to several Areas, as specified in the [app requirements](../notes-app-requirements-v1.md).

## What you can do

- Open a saved note and tap **Edit Areas**. Select one or more Areas, then tap **Save**. Clear every selection to move the note to **Unsorted**. Cancel closes the picker with the saved selection intact.
- Open any Area to see its notes and count. Renaming or recoloring an Area keeps its notes attached. Deleting an Area asks for confirmation and removes only its assignments. Notes that belonged solely to that Area appear in Unsorted.
- Filter All by one or more Areas. Selecting Work and Fitness shows notes in either Area. Search and the note type filter narrow those results. All still shows every saved note when the Area filter is set to Any.

The increment starts with filing from note detail. Filing during capture, manual tags, pinning, automatic filing and daily snapshots remain separate roadmap items.

## Proposed storage change for review

Add a V5 Core Data model with an Area record and a membership record linking a note to an Area. Retain the stable string IDs already used for the six starter Areas and custom Areas. Each membership records that the user assigned it manually. Inverse relationships and the existing private writer keep assignments in the same local database as notes. The writer rejects duplicate note–Area pairs and invalid Area IDs and saves each selection change as one transaction.

On first open, V5 imports the current names, colors, IDs and order from the library’s existing Area preferences. Seed the six defaults only when no preferences exist. A saved empty list stays empty. Record import completion in the same database transaction so retry or relaunch cannot duplicate or recreate Areas. Keep the original preference data for recovery. If the data is unreadable or saving fails, report the Area problem and offer retry while the note library stays available.

Preserve the V1–V4 model files and migrate existing notes, audio and transcripts. Existing notes start Unsorted. Updating Areas changes membership only. Notes, original recording bytes and transcript text retain their existing data. Area deletion removes membership rows in the same transaction and keeps each note and its content. This proposal covers local storage. CloudKit and editable Markdown remain separate designs.

## Checks for this increment

- Use disposable libraries to test V4 → V5 migration with text, a recording and a saved transcript. Verify note IDs, text, transcript search and original audio bytes after reopening. Recheck older database versions supported by the app.
- Test preference import for custom Areas, starter defaults and a saved empty list. Repeat after a simulated failure and relaunch. Verify one import, preserved IDs and clear recovery for unreadable preferences.
- Test multiple assignments, removing one or all, renaming an assigned Area, deleting an Area with notes, and a failed save that leaves the last committed selection intact.
- In the Simulator, check that filing updates counts and Area grids, that multi-select Area filters combine with search and note type, and that assignments survive relaunch.

## Owner walkthrough

Create a disposable note. Open it, select Work and Shopping in **Edit Areas**, and save. Find it in both Area grids and through search with either Area filter. Relaunch to confirm both assignments survived. Remove both selections and check that the note appears in **Unsorted**.

Approval covers the V5 model, import of existing Area preferences and manual filing behavior above.

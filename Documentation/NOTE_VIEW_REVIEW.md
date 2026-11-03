# Note reading/list view corrections

Date: 1 November 2026. Status: owner-requested display corrections implemented and Simulator-tested, awaiting review.

- Web URLs inside the note body are indigo, underlined and tappable in the reading view. Detection and styling are presentation-only; literal Markdown, whitespace, Unicode and URL characters are preserved. Formatting runs off the UI thread and does not fetch linked pages. Tapping uses the system URL-opening action.
- Removed the separate “Source links” section. Original source metadata remains stored; the reading view no longer duplicates the body’s links.
- A note with an empty/whitespace-only title shows its body once in the Library, starting from the beginning of the body, with no “Untitled note” placeholder or generated heading. The reading view omits the absent title. A supplied title keeps its normal heading and body preview. This never generates or persists a title from the body.

## Verification

**Eight focused tests passed** in Xcode 27.2 / iPhone 18 Pro iOS 27.2 Simulator: three formatting/title policy tests; one body-first/inline-link UI journey; all three existing editor/save-error journeys; and combined text/URL Share Sheet capture with the main app terminated and reopened.

Checks cover exact UTF-8 text preservation including literal Markdown/emoji, multiple web links and punctuation/encoded URL destinations, styling attributes, no implicit file/mail links, immediate body typing and optional-title editing, Save/retry/discard and restart behavior, no duplicate source section, and actual inline-link tapping that opens Safari. Both reading/list screenshots were visually inspected: the URL is underlined/colored in detail, and the list shows the body with no placeholder title.

Evidence: `/private/tmp/MyBrainApp-LinksTitles-v1.xcresult` and `/private/tmp/MyBrainApp-LinksTitles-v1.log`. Two screenshots were copied into this chat's `note-view` visualization folder. Tests use isolated notes; existing notes, storage schema and permissions were not changed. The unchanged full storage suite was not rerun. This does not establish a complete accessibility audit or physical-device behavior.

Open the updated app with **⌘R** in Xcode. Existing untitled notes should immediately use their body in the list. Open a note containing an HTTP(S) link and tap it; no re-save or data migration is needed. List rows still open the note rather than opening a website.

No commit/push, dependency installation or transcription/image/live-folder work was performed. Stage 4 search/accessibility remains the next separately reviewed milestone.

# Stage 4 — find and review notes

Date: 2 November 2026. Scope: owner-authorized local keyword search and basic accessibility. Stop for review before Stage 5.

## Behavior

- Search current titles and note bodies, including text imported through the Share Sheet. Case and accents are ignored. Every space-separated word must appear somewhere in the title/body; punctuation is literal. Blank search shows all notes in newest-first order.
- Updates after saving edits, creating a note while searching, or importing shared captures. Search does not change stored content. It uses local Core Data queries on a background context, with a short typing delay and stale-result protection; no network, service, package or model migration.
- No-results offers Clear search. Search failure offers retry/clear and keeps New Note available. Queries beyond 256 characters or 32 words show an explanation.
- Native search at regular text sizes; a growing text field at accessibility sizes avoids clipping in the tested system search bar. Note rows have descriptive labels and dates; body previews are bounded without truncating saved content. Large text can wrap fully in rows.
- The editor scrolls at accessibility sizes, with growing Save/Cancel controls in its content. Save errors wrap and retain drafts. Normal-size editor behavior stays body-first with optional title.

## Verification

Xcode 27.2, iPhone 18 Pro / iOS 27.2 Simulator. **23 unit/integration tests and seven distinct UI journeys passed across focused runs.** Tests used isolated synthetic stores; no user notes were reset.

- All 23 storage, migration, capture import, presentation and search checks passed in `/private/tmp/MyBrainApp-Stage4-Final-v3.xcresult` (log with the same stem). Six new search checks cover title/body matching, accents/case, Unicode, literal punctuation/URLs, edited content versus original capture, imported notes/order, query limits and bounded previews.
- Both regular-size search journeys and all three existing editor journeys passed in `/private/tmp/MyBrainApp-Stage4-SearchUI-v2.xcresult`: matching, editing, clearing/no-results, injected search failure/retry, capture while filtering, rapid query changes, immediate typing, failed-save/startup retry and restart persistence. That run still failed its separate contrast audit; the failure was fixed and rerun below.
- Largest accessibility text journey passed in `/private/tmp/MyBrainApp-Stage4-A11y-v6.xcresult`: create, injected save failure with draft retained, visible error/retry, save, Library and detail. Automated contrast, Dynamic Type, touch-region, description, clipping and trait audits passed on empty Library, visible editor-error state and populated Library. Earlier failures exposed system search-bar clipping, capped toolbar text, compressed error text and weak helper/action contrast; these drove the layout/color changes. No audit issues were suppressed.
- Inline-link opening/body-first presentation UI journey passed in `/private/tmp/MyBrainApp-Stage4-SearchUI-v1.xcresult`; its other Stage 4 cases initially failed and are superseded by the later runs above.

The five Share Sheet UI journeys were not rerun; import/inbox/migration integration checks were. No complete VoiceOver spoken traversal, real-device test, dark-mode audit, older-OS run or large-library performance test was performed. Detail was visually reviewed at the largest text size, without a separate automated audit.

Review screenshots are in this chat’s `stage4` visualization folder: `12-Search-title-and-body.png`, `13-No-results.png`, and final `14-Largest-text-error-review.png`, `15-Largest-text-library-review.png`, `16-Largest-text-detail-review.png`. Files without the `-review` suffix for the largest-text screens are earlier diagnostic captures.

## Owner walkthrough

1. Open Library and search for a word in a saved note’s title or body. Try two words and different capitalization.
2. Open a match, edit/save, return and search for the new word.
3. Search for something absent, then Clear search. While filtering, use New note and save a matching note.
4. Try larger text in iPhone Accessibility settings. Review Library, editor and reading view. Check spoken navigation with VoiceOver on the real phone.

## Limits and next gate

This is literal substring search, not semantic search or ranked retrieval. No large-library performance target is claimed. Real-device operation, VoiceOver spoken traversal and the full Stage 5 offline acceptance walkthrough remain pending. No voice, image, sync, AI, backup or live Markdown-folder capability is added. No commit or push was created by this milestone.

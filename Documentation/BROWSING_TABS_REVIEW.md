# Browsing tabs review

## Design and behavior

All, Areas and Insights share one local note library. The supplied [Figma board](https://www.figma.com/design/PTogzJOAqadwltZXQ3krta/MyBrain?node-id=2-2) informed the tab icons, gradient, capture controls and card layout. The [requirements](../notes-app-requirements-v1.md) identify two revisions pending on the Figma board. Areas uses circles and Insights uses a swipe deck.

- **All.** Open a note from the two-column grid, play original audio from a card, search from the header, or use the bottom bar to capture text or voice. The grid switches to one column at accessibility text sizes. Filters last for the session. Oldest/latest sort persists locally.
- **Areas.** Tap + to create an area. Long-press to rename, recolor or delete it. Tap a circle to expand it, then Open notes to see its contents. Unsorted opens the existing note library. Reduce Motion disables drift.
- **Insights.** Notes with the same web URL produce a local connection card. Tap a source to read it. Swipe or use the buttons to rate a pair, then use Undo to reverse a rating. Feedback survives relaunch. Up to 15 cards can be reviewed per day.

## Scope still open

The six starting areas and user-created areas have local names and colors. The current note model has no area memberships. Notes therefore appear in Unsorted, and filtering on a named area yields no matches. Note assignment, scheduled filing, daily snapshots, priority and urgency ranking, image capture and transcription need separate implementation. The deck currently supports shared-link connections. Semantic connections, contradictions, patterns, Remember cards, backlinks and learned ranking are still open. The existing recorder opens as a sheet and automatically saves when stopped. A floating recorder across the tabs is a separate interaction checkpoint.

For owner review, create two disposable notes with the same web URL, check both appear on All and under Unsorted, then open Insights and swipe their connection. Try Undo, reopen a source, and relaunch. Also check one-tap voice capture and automatic saving from All on the device selected for acceptance.

## Pro Max installation and voice startup investigation

The Pro Max showed the earlier Library screen after the interrupted UI test. Inspection of its installed app confirmed a different executable from the tab build and no compiled tab artwork or browsing gradient. That build already contained recording autosave. A successful compile alone did not establish that the updated app had launched.

For the reported pre-timer failure, microphone permission was granted in the Simulator. Core Audio logged device errors around the attempt, but the older app did not record which startup operation threw. The fixture bypassed input activation and recorder preparation. The updated startup waits through the inactive permission transition, activates input before creating a draft, uses the active session’s sample rate, checks for an input route and reports the failing operation. Existing saved audio and journals continue through the same persistence path. The exact historical cause and audible microphone capture require separate verification.

Direct Simulator deployment then exposed a second visual issue: the first installed tab build showed the controls but rendered both loose PNG references blank. Packaging the two images in the named asset catalog fixed the visible result. The final installed executable matched the built executable byte-for-byte. A fresh Pro Max screenshot showed All, the three bottom tabs, gradient and mic orb with an empty library. This verifies the home screen on that Simulator, not every gesture or an audible recording.

The owner’s 20:58 screenshot was matched to the live Pro Max log. AAC was configured at 48 kHz mono and microphone authorization was allowed. Core Audio then returned Audio Queue invalid-device error -66680 while initializing Default-InputOutput. Device Hub showed Input set to System. The Mac exposed a built-in microphone, and the Pro Max was explicitly switched to MacBook Air Microphone. A failed preparation now offers route-specific guidance on Simulator and makes a fresh attempt retryable when its never-started staging files can be cleaned up.

## Completed UI verification · 8 November 2026

The resumed five-scenario run on 5 November passed Insights swipe/undo/source navigation and persisted feedback, three-tab navigation back to capture, and generated-audio automatic save/playback after relaunch. It exposed two defects. The expanded Areas “Open notes” action needed an explicit navigation path, and the sort row's blank middle was outside its tappable shape. Both were corrected.

The Areas creation/relaunch/open-notes/Unsorted retest passed in /private/tmp/MyBrainResumeFixesNov5.xcresult. The final full-row sort selection/filter/relaunch test passed in /private/tmp/MyBrainSortNov5.xcresult with zero failures. The other three passing scenarios are recorded in /private/tmp/MyBrainResumeNov5.xcresult. These are five passing scenarios across focused runs, not a passing full regression suite. The result bundles include the earlier failures.

Screenshots were visually checked for the All grid, gradient, capture orb and Areas circles. Actual microphone input and audible playback of the owner's voice after switching the Device Hub input remain unverified. This UI checkpoint is ready for owner review; the separately prepared transcription foundation still needs its approved integration checkpoint.

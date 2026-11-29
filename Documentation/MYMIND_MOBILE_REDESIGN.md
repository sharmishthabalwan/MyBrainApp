# MyMind mobile → Jot · design direction

**Parked by the owner on 28 November 2026.** Retain this proposal for later; continue the existing UI and functional roadmap. Do not apply the native redesign without renewed approval.

28 November 2026 · Historical design direction: use MyMind closely as the design/UX reference, with each platform following its native form. This supersedes the earlier custom pink-gradient/orb visual direction where it conflicts. It does not cancel required Jot behaviours or activate unbuilt features.

**[Open the clickable mobile proposal](mymind-mobile/index.html).** This is a design demo with synthetic content, not a new iPhone build. Existing application sources/library are untouched.

## Reference checked

Inspected the current public iPhone App Store reference, version 4.3.0 (release 21 November 2026), on 28 November. Screenshots 1 and 8 show the mobile collection: light grey canvas, quiet header, orange Add, mixed-height cards, bottom search/compose and three-tab navigation. Other App Store panels are marketing artwork, not complete interactive-state specifications. Public materials do not establish exact measurements or every gesture; this proposal does not claim pixel-perfect parity with unseen states.

Sources: [official App Store](https://apps.apple.com/us/app/mymind-extend-your-mind/id1520332347), [official Spaces/navigation explanation](https://mymind.com/how-to-get-the-most-out-of-spaces). Reference URLs/version are retained in `/private/tmp/JotMyMindReference/appstore-reference.json`. Vendor artwork/logos are reference material, not Jot assets; demo cards/icons use original text and code-drawn graphics.

## Screen mapping

| Feature | Proposed Jot treatment |
| --- | --- |
| Library | Compact header; muted grey background; two-column mixed-height cards; thin shadows; image/text/audio cards. Pinned group first, both groups latest text edit first. |
| Search/filter | Bottom search pill, adjacent compose/mic actions; type/Area filters as compact chips. Local keyword search remains the implemented capability. |
| Navigation | MyMind-style simple three-tab structure. Keep **All / Areas / Insights** for Jot's current feature meanings; no automatic rename into Smart Spaces/Serendipity. |
| Areas | Quiet collection cards and a simple picker; preserve multiple manual assignments and local names/colours. No automatic classification claim. |
| Note detail | Original content prominent; optional title; tap-to-edit; save on Back; icon-only pin at top right; inline links and Area chips. |
| Add / photos | Orange Add opens a clean capture sheet; photo draft shows ordered originals and configurable 10-photo limit. Video remains a future implementation, capped at configurable 60 seconds. |
| Voice | Matching simple sheet, duration/waveform, instant Pause, paused playback/Resume, confirmed Delete, same primary Record→Save action. No lock gesture. A matching mic in the bottom capture area keeps one-tap access; its location is a Jot adaptation. |
| Insights | Focused single-card presentation; existing local insights only. Proposed AI/rediscovery features stay labelled pending. |
| Backups / Share Sheet | Calm native sheets, explicit Save/export results and recoverable errors; backup/recovered-library boundaries preserved. |
| Car / widget / Mac | Carry colour/type/icon consistency, not a phone masonry grid. Car remains horizontal 5:3, voice-only and host-template constrained. Mac/Watch/Android UI is not silently added. |

Tokens in the proposal are measured choices for review, not extracted proprietary values: cool canvas `#f1f2f7`, white cards, orange `#ff5b25`, ink `#30343d`, muted text `#7e8798`; 12-point card corners, 10-point grid gap and at least 44-point actions. Keep a list layout for accessibility and large text; Dynamic Type, VoiceOver, contrast, dark mode and reduce-motion checks remain native acceptance requirements.

## Review checkpoints

1. **This visual mapping/proposal.** Review Home, search, Areas, note detail, Add and recorder. The demo also sketches photos, Insights, backups, Share Sheet and car styling. Interactions are simulated; no microphone, real playback, upload or persistence.
2. **Native Home/search/capture shell.** After review, implement a narrow isolated current-source overlay. Check browse/open/search, pinned-first ordering, keyboard/safe areas, large text and capture reachability; show actual Simulator screenshots.
3. **Detail/Areas and capture sheets.** Apply the same components while preserving inline-edit/save-on-Back and recording/storage contracts. Verify save failure and relaunch in disposable libraries.
4. **Remaining platform surfaces and integration.** Review photos, backups, system controls and constrained car presentation; only then integrate the reviewed UI. Storage/queue/migration/account changes retain their separate gates.

The full native redesign crosses shared screens and navigation, so it needs the review required by AGENTS.md: “Present a plan and obtain review before large refactors”. The concrete proposal above is the review artifact; no app-wide refactor has started. No agents, installs, account changes, commits or pushes are part of this checkpoint.

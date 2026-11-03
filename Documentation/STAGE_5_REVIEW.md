# Stage 5 — text/URL prototype acceptance

Date: 3 November 2026. Owner authorized Stage 5 and chose **Simulator checks only for now**. Scope: verify the existing text/URL prototype, document reproducible review steps and remaining gates. No new product features, account changes, paid enrollment, schema changes, commits or pushes.

## Verification result

**Simulator functional walkthrough completed; ready for owner review.** Latest results cover **34 passing automated scenarios** (23 unit/integration + 11 UI) and a **passing direct Safari Share Sheet walkthrough**. One Safari automation scenario remains unreliable; the automated suite is **not fully green**.

| Check | Result and evidence |
| --- | --- |
| Storage, migration, inbox/provider safety, search and presentation | All 23 passed in `/private/tmp/MyBrainApp-Stage5-Acceptance-v2.xcresult`. |
| UI capture/edit/retry, search, accessibility, links and host-based sharing | Ten UI journeys passed in that complete run. The paste/edit/discard/restart journey subsequently passed in `/private/tmp/MyBrainApp-Stage5-Focused-v3.xcresult`, making 11 passing UI scenarios. |
| Safari capture — direct verification | Passed using computer control on 3 November, in an isolated library/inbox. With MyBrain terminated: Safari Page Menu → Share → MyBrain → review → Save. Relaunch/import, search `mybrainshare`, open the note, terminate/relaunch again. One untitled note remained. A read-only SQLite assertion confirmed the body and original source-URL metadata exactly equal `https://example.com/MyBrainShare/Keep%20Case?x=1&y=2#Source`. Separate original source text is correctly empty for this URL-only input. |
| Safari UI automation | Still failing intermittently on Safari keyboard focus. Latest artifact: `/private/tmp/MyBrainApp-Stage5-Safari-v6.xcresult`. An earlier focused run completed the actual save/import/exact-URL assertions but exceeded its initial extension-screen timeout. Direct verification above supplements this test; it does not turn its automated result green. |
| Release Simulator configuration | App and extension build succeeded; `/private/tmp/MyBrainApp-Stage5-ReleaseBuild.log`. Build/package inspection only, not a Release runtime test or an iPhone/App Store archive. |

Logs share the result bundles' stems with `.log`. Temporary artifacts may be removed by the OS. The direct Safari fixture used `MyBrainUITests/58B085B1-3FEC-416F-9679-9CA793C4F538`; the normal library was not reset, deleted or used for fixtures. Normal launch clears the expiring Share Sheet test route.

Changes in this milestone are documentation and UI tests only. Search tests avoid repeatedly tapping an already focused field, which opens selection menus. The paste test allows the non-accessible system privacy banner to finish before tapping Save, and now requires the editor to disappear after committing. Safari test selectors/focus handling were updated for the observed address capsule, translation/Reader states and slower remote-extension startup; keyboard-focus automation still needs hardening. Assertions were not skipped or suppressed. The initial v1 run was intentionally interrupted; v2 passed 33/35, and only the affected cases were rerun afterward.

The helper app is built/installed with the commands in [README](../README.md). It is separate from the product and has no library/App Group access. Tests use isolated synthetic stores and inbox namespaces.

## Five-minute Simulator walkthrough

1. Open `MyBrainApp.xcodeproj`, choose **MyBrainApp → iPhone 18 Pro**, then **⌘R**. Keep the existing app installed.
2. Tap New note and type `A small telescope idea` in the body, leaving the title blank. Save. The Library should start the row with the body, without an invented title.
3. Open the note, edit the body to add `Visit the coast`, and Save. Search `TELESCOPE coast`; the note should match. Search `no-such-note`, then Clear search to restore the list.
4. Open Safari on the simulated iPhone. Share a synthetic URL through **Page Menu → Share → MyBrain**. Review and Save, then return to MyBrain. Search for a distinctive part of the URL and open the note. The body link should be styled and tappable, with no duplicate Source links section. Opening a website is separate from saving its URL.
5. Stop the app in Xcode and run it again. Confirm both saved notes and the edit remain. Cancel a fresh unsaved note and confirm it is not added. Unsaved drafts are not preserved across termination.

Keyboard help for this installed Xcode: **Device Hub → Device → Keyboard → Toggle Software Keyboard**. Tap the body first. English (India) is available as a separate keyboard; hold the globe key to select it. English + Hindi remains available independently. The app itself does not transliterate notes.

## Evidence and limits

Release build evidence: `/private/tmp/MyBrainApp-Stage5-ReleaseBuild.log`, ending **BUILD SUCCEEDED**. The app and extension both package version 0.1.0 / minimum iOS 18.0; generated Simulator entitlements contain the same approved App Group. The product contains neither the test helper nor a unit-test bundle and requests no new permission descriptions. This is a build/package check, not a Release runtime test or a signed iPhone/App Store archive. The build emitted App Intents metadata-skipped and signed-binary stripping warnings; no Swift compile errors occurred.

Only the installed iOS 27.2 Simulator is tested; the provisional minimum is iOS 18. The owner reports iOS 26.7.1 on iPhone 15 Pro Max, which remains unverified.

No disconnected-network test is claimed: the Simulator uses Mac networking, and neither Mac networking nor privacy/security settings were changed. Local capture/search paths do not issue network requests in the inspected product code; Safari's webpage/link opening can use networking. Physical airplane-mode behavior remains a separate gate.

## Remaining acceptance gates

- **Real iPhone:** signing/App Group provisioning, host-app sharing, exact Unicode/multiline/URL preservation, airplane-mode create/edit/share/search, app relaunch and phone restart, one note per capture, cancellation/retry and spoken VoiceOver navigation. Deferred at the owner's request. The read-only signing check found no valid local identities; no account settings were changed.
- **Recovery:** export, backup and clean restore are not implemented. Use synthetic examples until recovery is proven. Unsaved editor drafts are not autosaved.
- **Broader PRD:** voice/audio retention, organisation, sync, live Markdown/Obsidian reconciliation, AI, images, macOS, Watch and CarPlay remain separate reviewed work. This prototype is not full PRD M1 completion or App Store acceptance.
- **Other unproven behavior:** older OS versions, large-library performance, true disk exhaustion, process termination during a write, full host-app/provider coverage, full dark-mode and VoiceOver audits.

## Review boundary

Review the existing prototype and report any capture/search/reading changes. Stage 5's Simulator work does not close the physical-device gates or authorize the next feature milestone. No physical-phone preparation is requested during this Simulator-only review.

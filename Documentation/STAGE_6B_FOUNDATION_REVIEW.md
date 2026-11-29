# Stage 6B foundation checkpoint

Date: 5 November 2026. The owner approved the Apple-first installed-assets-only pilot and V4 transcript design in [the engine review](STAGE_6B_ENGINE_REVIEW.md). They then requested separate work while the other chat finishes its shared screen/project changes. This checkpoint respects that boundary.

## Ready locally

- A native Apple saved-file transcription engine with runtime OS/device/locale/model checks, finalized text only, bounded output and cancellation. No model download, permission request, third-party dependency or server fallback.
- V4 model source with a separate Transcript entity, provenance and optional inverse note/audio relationships. V1–V3 are unchanged. The live project and `.xccurrentversion` still select V3: the owner's database has not been migrated by this work.
- Transcript persistence and one-job service: durable attempt states, explicit recovery/retry, previous successful text retained after failed retries, and attempt/source checks rejecting outdated results. Original note text, audio and timestamps are preserved. SQL search supports words spanning title, body and saved transcript.
- Twelve new unit/integration scenarios and a reproducible temporary test-project preparation script.

These new files are deliberately **not connected to the current Xcode project or screens yet**. The app's existing search still uses title/body only. No Transcribe control is available from this checkpoint. Integration remains approved but waits for the other chat to finish; no repeated engine/schema approval is needed.

## Verification

Tests use a build copy of merged PR #1 (`d7a62bd`) plus the new components and V4, with a separate Simulator bundle (`local.mybrainapp.transcriptionharness`) and separate App Group. This avoids replacing or migrating the live app or importing its Share Sheet inbox. It is not a worktree or a changed live project.

| Evidence | Actual result |
| --- | --- |
| `/private/tmp/MyBrainApp-Stage6B-Foundation-v1.xcresult` | 45 unit tests passed: all 34 PR #1 baseline checks and the initial 11 transcription checks. |
| `/private/tmp/MyBrainApp-Stage6B-Foundation-v2.xcresult` | Final 12 transcription checks passed, including the added V3 audio relationship/exact-byte migration test. Overall, 46 distinct unit scenarios have passing results across these focused runs; no claim they all ran in one invocation. |
| `/private/tmp/MyBrainApp-Stage6B-Foundation-Release.log` | Release Simulator build passed, including the new engine and storage components. Expected AppIntents-metadata/ad-hoc extension stripping warnings only; no Swift compile errors. Build only, not a Release recognition/runtime test. |

Coverage includes exact Unicode transcript/reopen/search, original note fields/audio bytes, failed commit and retry, previous-result retention, stale/cancelled attempts, interrupted pending/running work, missing/changed source handling, empty/oversized output, single-job cancellation, unavailable-model behavior, and V1/V2/V3 → V4 migration including V3 audio.

The real Apple readiness path returned unavailable in this iOS 27.2 Simulator. Recognition results in other tests are explicitly generated fixtures. No actual recognition, microphone recording, speech-model installation, real-phone accuracy, airplane-mode behavior or UI acceptance was tested. This checkpoint does not resolve the earlier Safari automation or large-text contrast findings.

## Reproduce the component checks

The original foundation snapshot was `/private/tmp/MyBrainApp-TranscriptionHarness-3h3y7f3i`. Its result bundles and logs may be cleared by the OS. The test helper now copies the current integrated project with an isolated bundle and App Group. Run `python3 Tests/Support/prepare_transcription_harness.py` from the project folder, then open the printed project path and run `MyBrainAppTests`. These runs use the current model.

## Next integration checkpoint and PR review

PR #1 is already merged into main. As of today's fetch, `origin/main` remains `d7a62bd`. No new merge is needed for the foundation work. The other chat's uncommitted changes must be reviewed and preserved before shared-file integration. Nothing from this checkpoint has been committed, pushed or merged.

After that chat finishes: reconcile its latest files, add these sources/tests and V4 to the real project, connect the existing writer and note detail/search, recover interrupted jobs once at startup, and cancel foreground work on leaving the app. Run regression/UI checks before presenting a transcription PR. Do not merge an unconnected foundation as though it delivers the user feature.

For the eventual PR, the owner only needs to review:

1. **Behavior:** record → save → transcribe → compare with playback → reopen → search. Existing text notes and recording playback still behave as expected.
2. **Evidence:** my short pass/fail summary, clearly separating fixture checks from real-phone recognition. I handle code, database migration and original-audio preservation review.
3. **Limits:** unavailable/missing models keep the audio safe; no downloads/cloud processing; phone accuracy and offline acceptance remain pending until actually tested. Approving merge means accepting these clearly stated limits, not claiming production readiness.

No manual test is needed for this unconnected component checkpoint. Stop here while the other chat finishes; retain the current UI and all unrelated changes.

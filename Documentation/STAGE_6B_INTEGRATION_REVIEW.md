# Stage 6B transcription integration

12 November 2026. The browsing UI checkpoint finished, and the approved Apple transcription pilot is now connected to the app. The pilot uses speech assets already installed on the device.

Open a saved recording and use **Transcribe** below playback. The section shows the saved text, language and progress or availability. You can cancel or retry a transcription. Audio playback remains available when transcription is unavailable. Search can match words across a note’s title, body and saved transcript.

The app now selects the V4 database model. Transcript writes use the same Core Data writer as notes. Startup marks interrupted jobs for retry. Completed text remains separate from the note body and original recording.

## Verification

- The Release Simulator build passed. Its compiled database model selects V4, and the generated transcript fixture is limited to isolated Debug UI tests.
- All 46 unit tests passed together in the integrated build. They cover migration from V1, V2 and V3, original recording bytes, transcript persistence, retries and cancellation.
- All four selected UI tests passed. They cover generated transcript save, relaunch and search, Apple transcription unavailability with playback still offered, and the existing text capture and title/body search flows.
- The tests use a temporary copy of the current app with a separate Simulator bundle and App Group. This keeps test data out of the regular library. The Release build uses the working project.

Evidence is in the temporary directory `/private/tmp/MyBrain-6B-integration-9snbbf_0`.

## Owner review

Run the updated app in Xcode and open a saved recording. In the Simulator, check that **Transcript** explains availability and that **Play recording** still works. On a supported iPhone with the required English speech assets already installed, transcribe a short disposable recording. Compare it with playback, relaunch the app and search for a word from the recording.

Real speech accuracy and airplane mode transcription await iPhone testing. The V4 migration checks used disposable libraries. The changes are local and ready for checkpoint review.

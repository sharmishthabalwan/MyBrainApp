# Stage 6B — offline transcription proposal

Date: 3 November 2026. The owner asked to move forward and publish existing work as a PR. This document scopes the next reviewable increment; it does not approve dependency/model downloads, new permissions or a database migration. Earlier manual acceptance and real-phone checks remain pending.

Checkpoint 1 findings and the concrete next approval are in [the engine review](STAGE_6B_ENGINE_REVIEW.md). The owner authorized this feasibility checkpoint by asking to continue; integration, downloads and migration remain separately reviewed.

**Implementation approval received:** Apple-first installed-assets-only pilot and V4 transcript design. [Foundation checkpoint](STAGE_6B_FOUNDATION_REVIEW.md) records isolated verification and the pending screen/project integration while the other chat finishes. No model downloads or new permissions are approved.

## Intended result

Open a saved recording, tap Transcribe, and see searchable text without losing the original audio. Start with English (India). Keep recording/save/playback usable when transcription is unavailable or fails. No cloud upload, live dictation, AI rewriting, sync or background-processing promise.

## Engine decision

| Candidate | Benefit | Gate before implementation |
| --- | --- | --- |
| Apple Speech | Native integration without a third-party SDK. SpeechTranscriber exposes device/locale support checks; Apple manages speech-model assets. | Verify actual device, English (India), installed assets, API permissions and minimum OS. Models may require initial download. Never fall back to server processing. |
| Parakeet through FluidAudio/Core ML | A local Swift integration candidate that keeps the owner's Parakeet preference viable. | Review an exact pinned package/model, licence, total download/storage, deployment support and phone memory/performance before requesting installation approval. Published desktop throughput is not iPhone evidence. |

Recommendation: first establish native on-device feasibility and compare a small shared English (India) sample set before declaring either engine more accurate. Do not silently choose Apple over Parakeet. An Apple-first pilot is the smaller integration if its device/locale checks pass; Parakeet remains an explicit alternative. Neither engine is installed or integrated by this proposal. Offline means recognition after required assets are installed, not a guarantee of first-run operation without downloads.

## Small checkpoints

1. **Feasibility and engine choice:** report supported OS/locales, required assets and permissions, exact dependency/model costs if Parakeet is selected, and a concrete integration proposal. No downloads or schema changes in this checkpoint.
2. **Transcribe a saved recording:** engine boundary separate from recording; explicit pending/running/unavailable/error states and retry. Propose durable transcript storage, engine/locale provenance and stale-result protection for approval before migrating. Keep transcript separate from original content and user edits.
3. **Find and verify:** display transcript with playback, search its text, preserve it across relaunch, and test retry/cancellation without duplicated or overwritten results. Recheck text/Share Sheet capture.

## Engineering checks and owner walkthrough

Automate state/retry/save-failure/relaunch and search using clearly labelled fixtures. Check real recognition separately with reference phrases: English (India), proper names, numbers, silence and background noise. Measure speed, memory and accuracy on the actual phone; Simulator fixtures cannot establish these. Real-device tests remain deferred under the owner's Simulator-only preference, so engine quality/offline acceptance cannot be completed yet.

When ready: record a short phrase → Save → Transcribe → compare text with playback → relaunch → search a phrase. Later repeat in airplane mode after installing assets; verify unavailable assets produce an honest explanation and keep audio safe.

## Sources checked

- [Apple SpeechTranscriber](https://developer.apple.com/documentation/speech/speechtranscriber): check availability and supported locales at runtime.
- [Apple AssetInventory](https://developer.apple.com/documentation/speech/assetinventory): system-managed speech asset lifecycle.
- [FluidAudio](https://github.com/FluidInference/FluidAudio) and [ASR guide](https://github.com/FluidInference/FluidAudio/blob/main/Documentation/ASR/GettingStarted.md): local Core ML integration candidates; package/model selection still requires review.

The separate `work/transcription-comparison` folder is unchanged. Stage 6A's open contrast finding, real microphone checks and earlier Safari automation issue remain visible in its review. No quality claim or new test pass is implied by this plan.

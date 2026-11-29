# Stage 6B checkpoint 1 — transcription feasibility and integration proposal

Date: 3 November 2026. The owner requested continuation of [the plan](STAGE_6B_TRANSCRIPTION_PLAN.md). This checkpoint is research, source inspection and a temporary read-only capability probe. No app implementation, package/model installation, permissions, migration, commit or push was performed.

**Owner approved:** Apple-first installed-assets-only pilot and V4 transcript design. The owner subsequently instructed separate work while the other chat finishes shared files. [Foundation results](STAGE_6B_FOUNDATION_REVIEW.md) record what is built and what still needs integration.

## Approved recommendation

Use **Apple SpeechAnalyzer + SpeechTranscriber first**, behind an engine boundary that can later accept Parakeet. This is a smaller native integration, not an accuracy verdict. Start with explicit English (India); resolve its supported equivalent at runtime and display the actual selected locale. Do not silently choose another language or upload audio. Unsupported hardware, language or missing assets must leave the saved recording playable and show an explanation.

Keep the app's iOS 18 minimum. Gate this engine behind iOS 26+; on earlier OS versions, capture/playback continue and transcription is unavailable. The owner-reported iPhone 15 Pro Max / iOS 26.7.1 meets the OS condition only: actual device capability and installed English assets remain unverified. Apple's API is also available on macOS 26+, leaving a future native Mac path; no Mac target or sync is added.

Parakeet remains a viable alternative pending a separate dependency/model approval. Do not replace the owner's preference silently. If the owner chooses Parakeet first, complete its pinned artifact and installation proposal before integration.

## Evidence and limits

| Check | Actual result |
| --- | --- |
| Shared checkout | HEAD contains merged PR #1 (`d7a62bd`); fetched `origin/main` agrees. Other chat has uncommitted UI/project/test changes. No switch, reset, stash, staging or edits to those files. |
| Installed SDK interface | SpeechTranscriber / AssetInventory / SpeechAnalyzer audio-file entry points are OS 26+. Availability, equivalent/supported/installed locales and asset-status APIs are present. |
| Temporary Simulator probe | On booted iPhone 18 Pro / iOS 27.2, `SpeechTranscriber.isAvailable=false`. The probe stopped there. No recognition, asset reservation/download, microphone access or permission request. |
| Compile smoke check | Swift 6 probe compiled with iOS 18 target and OS 26 guard, exit 0. Clang emitted a macOS 27.2 sysroot warning even with the explicit iPhoneSimulator SDK path; this is not a clean SDK-warning check or an app build. |
| Recognition quality | Not tested. No benchmark, speech recognition, Indian-accent accuracy, real permission flow or airplane-mode result is established. |
| Repository app tests | Not rerun: this checkpoint changes documentation only. Prior Stage 6A results remain scoped as recorded; concurrent UI changes are not validated here. |

Temporary evidence: `/private/tmp/MyBrainApp-SpeechProbe-_lh2yfj0/SpeechProbe.swift` and `result.log`. These are outside Git and may be cleared. Simulator unavailability cannot establish the phone's capability. Follow Apple's runtime support checks rather than inferring support from the phone name.

## Assets, permissions and alternatives

- **Apple:** models are managed in system storage. Check status and installed locales without starting recognition. A supported language may still need an initial network download; exact bytes depend on system assets and were not measured. No download is authorized or performed here. First pilot should use installed assets only and explain when setup is needed. A later explicit setup action can request assets after approval. No automatic network fallback.
- **Permissions:** Apple documents that the speech-recognition authorization process applies to the older SFSpeechRecognizer; SpeechAnalyzer modules keep voice data on device. For saved-file transcription using the new API, do not add the server-recognition permission or a new microphone prompt. Existing recording still requires its existing microphone access. Revalidate actual runtime behavior on the phone.
- **Parakeet candidate:** metadata checked for FluidAudio **v0.18.2**, released 1 November 2026. Its manifest declares iOS 17+/macOS 14+, with per-model differences; existing iOS 18 remains viable in principle, not build-tested. Swift 6.2+ package traits can opt out of TTS, diarization and the optional NeMo binary. No package was resolved or built.
- **Model candidate:** `FluidInference/parakeet-tdt-0.6b-v3-coreml`, revision `7dd20fe6b1797d35f5e3307e8b1732d9a178edfe`. It takes 16 kHz mono PCM, so decode/resample a working copy of saved M4A; never replace the original. The repository contains multiple variants and source artifacts; its roughly 3.59 GB total is not the required runtime download. A selected component manifest and hashes must govern installation, not a whole-repository download. For the standard v3 split components, the reviewed preprocessor/encoder/decoder/joint weights plus vocabulary alone total 482,077,150 bytes (about 482 MB), before model graphs/metadata, optional files, package overhead or temporary space. This is a lower bound, not an exact download quote. Runtime memory and phone throughput remain unmeasured.
- **Language/licence:** the v3 model's 25-language list includes English but excludes Hindi and Marathi; Indian English quality is not established by that list. FluidAudio's licence is Apache 2.0. The upstream model and converted model metadata identify CC BY 4.0, while the conversion README's licence paragraph says Apache 2.0. Preserve the upstream attribution requirements and resolve this inconsistency before distribution; do not treat the SDK licence as the model licence.

## Proposed implementation for approval — no schema change yet

1. Add an engine interface taking a verified saved asset, locale and cancellation token. An Apple actor owns one foreground transcription job. Use the SDK's audio-file analyzer and only finalized results. Do not hardcode an Apple sample rate; use compatible-format APIs/conversion where needed. Never route processing through SFSpeechRecognizer or a server fallback.
2. **Model V4 proposal:** add a separate Transcript entity with stable ID, optional inverse note/audio relationships, text, actual locale, engine identifier/version when exposed, on-device flag, creation/update times, source asset ID/checksum, status, attempt ID and safe error category. Optional/default-backed Core Data fields; retain V1–V3. CloudKit compatibility remains unvalidated. Original body, captured text, audio and user edits remain unchanged.
3. Persist pending/running/succeeded/failed state. On launch, an interrupted job becomes retryable; no automatic background work or download. A failed retry retains the last successful transcript. At commit, recheck the attempt ID and asset identity/checksum so cancellation, newer jobs or changed sources cannot apply stale results. Database failure must not claim Saved or erase audio.
4. Note detail offers Transcribe/Retry/Cancel and an honestly labelled transcript or unavailable/setup-needed message. No fake transcript in normal Simulator use. Search matches finalized, durably stored transcript text alongside title/body, preserving current AND-word and case/accent-insensitive behavior. Transcript text stays distinct from editable note text.
5. Keep schema/domain/repository/engine work separate from the other chat's active UI files. Before eventual view/project edits, inspect its latest changes and reconcile; a shared branch does not isolate concurrent work. Do not change `work/transcription-comparison`.

## Checks and owner walkthrough for the next checkpoint

After approval, test V1/V2/V3 → V4 preservation, transcript reopen/search, failed-save retry, duplicate/stale/cancelled work, interrupted-job recovery and unchanged original audio checksum. Clearly labelled fixture UI tests cover states but cannot prove recognition. The normal Simulator should honestly report this Apple engine unavailable. Keep earlier Safari and contrast findings open; no claim that all earlier issues are fixed.

When ready on a supported phone with installed assets: record a short English (India) reference phrase → Save → Transcribe → compare with playback → relaunch → search. Then repeat in airplane mode. Include numbers, proper names, silence and background noise, and record actual locale/asset/device/version and accuracy/speed. Phone testing remains deferred until the owner changes the Simulator-only preference.

**Approved by the owner:** Apple-first, installed-assets-only pilot plus the V4 transcript design above. Model downloads, installing Parakeet, cloud services and changing audio retention remain outside this approval. Stop at the next reviewed checkpoint and respect the later shared-file coordination boundary.

## Primary sources checked

- [Apple SpeechTranscriber](https://developer.apple.com/documentation/speech/speechtranscriber) and [runtime availability](https://developer.apple.com/documentation/speech/speechtranscriber/isavailable).
- [Apple AssetInventory](https://developer.apple.com/documentation/speech/assetinventory) and [SpeechAnalyzer overview](https://developer.apple.com/videos/play/wwdc2025/277/).
- [Apple speech permission guidance](https://developer.apple.com/documentation/speech/asking-permission-to-use-speech-recognition).
- [Apple DTS support guidance](https://developer.apple.com/forums/thread/802863): runtime availability rather than a published hardware list.
- [Pinned FluidAudio release](https://github.com/FluidInference/FluidAudio/releases/tag/v0.18.2), [Swift 6.2 manifest](https://github.com/FluidInference/FluidAudio/blob/v0.18.2/Package@swift-6.2.swift), and [SDK licence](https://github.com/FluidInference/FluidAudio/blob/v0.18.2/LICENSE).
- [NVIDIA model card](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3), [pinned Core ML model](https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml/tree/7dd20fe6b1797d35f5e3307e8b1732d9a178edfe), and [model size/licence metadata](https://huggingface.co/api/models/FluidInference/parakeet-tdt-0.6b-v3-coreml/revision/7dd20fe6b1797d35f5e3307e8b1732d9a178edfe?blobs=true).

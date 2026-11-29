# Tonight's Jot review

25 November 2026 · [Open all screens by feature](screen-gallery/index.html) for the full visual gallery. Start here for review decisions. You can review the screenshots without setting up each preview app. Work stayed in the existing branches; nothing was committed, merged or pushed. The original app/library was not replaced.

| Review | What to check | Evidence and limits |
| --- | --- | --- |
| [Photos](</Users/mauve/.codex/worktrees/media-capture-plan/MyBrainApp/Documentation/MEDIA_PHOTO_UI_REVIEW.md>) | Select several photos, their order/removal, Save and the configurable 10-photo / 60-second limits. | Four UI journeys pass, including native picker transfer. Main-library integration, video UI and real-phone/provider checks remain pending. Heading clipping is fixed; the focused save/restart/settings check passed again. |
| [Phone recording](</Users/mauve/.codex/worktrees/voice-shortcuts-plan/MyBrainApp/Documentation/PHONE_RECORDING_IMPLEMENTATION_REVIEW.md>) | One tap starts; duration/waveform, Pause/play/Resume, confirmed Delete and Save. No lock gesture. Leaving the app/interruption retains the existing protective auto-save. | Four distinct UI journeys and 11 storage checks pass with synthetic audio; the waveform follow-up also passes (five UI executions total). Actual microphone paused playback/continuity is not proven. |
| [Shortcuts](VOICE_SHORTCUT_NAVIGATION_REVIEW.md) + [Control Centre](CONTROL_CENTRE_REVIEW.md) | The first shortcut route opens the ready recorder without activating the microphone. | Two app-side navigation journeys and 13 state assertions pass. Actual Simulator Control Centre gallery/add/tap and closed-app opening now pass. Physical Siri/hardware and lock-screen acceptance remain pending. |
| [Horizontal CarPlay preview](CARPLAY_LANDSCAPE_REVIEW.md) | Horizontal 5:3 layout and clear Pause/Stop/Discard controls. | Earlier complete control journey passes with eight screenshots. Microphone off; real CarPlay recording/eligibility is separate. |

## Quick visual review

| Photos selected and ready to save | Phone recording controls |
| --- | --- |
| ![Selected photos](</Users/mauve/.codex/worktrees/media-capture-plan/MyBrainApp/Documentation/Images/MediaPhotoPreviewFullDisplay/Photos-09-Native-selection-loaded.png>) | ![Recording controls](</Users/mauve/.codex/worktrees/voice-shortcuts-plan/MyBrainApp/Documentation/Images/PhoneRecording/phone-01-recording.png>) |

| Native Control Centre gallery | Car preview is horizontal |
| --- | --- |
| ![Control Centre gallery](Images/ControlCentre/Control-01-Gallery.png) | ![Horizontal car](Images/CarPlayLandscape/Car-03-Recording.png) |

[Open the updated mission map](mission-map/index.html), then refresh if already open. Large stage badges, rings and bars distinguish tested isolated previews from features in the app. The branch view shows where each lives.

## One decision for the next storage checkpoint

[Review the multiple-audio and automatic-transcription proposal](MULTI_AUDIO_AND_AUTOTRANSCRIPTION_PLAN.md). Recommendation: preserve the current originals, add ordered recordings to each note through one writer, then introduce durable per-recording jobs using the existing on-device engine first. Internet reconnect should retry eligible jobs; no server upload or model download is assumed. This scope needs approval before changing the live model/export format.

Your [latest recording clarification](PHONE_RECORDING_REQUIREMENTS_2026_11_25.md) is recorded in the PRD. Appending recordings and automatic processing are requirements, not features already delivered in these control previews.

## Review in one reply

You can list changes by feature: “Photos: …; Recording: …; Shortcuts: …; Car: …; Storage proposal: approve / changes …”. The overlays stay separate until their integration checkpoint; a branch name does not mean a feature is already in your main Jot app.

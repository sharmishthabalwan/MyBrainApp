# Phone recording controls · reference review

**25 November clarification:** The owner supplied the missing instructions. No hold/lock is needed; tap starts recording, Pause permits playback/Resume, confirmed Delete preserves cancellation, and the primary control becomes Save. [Current canonical requirements](</Users/mauve/Library/Mobile Documents/iCloud~md~obsidian/Documents/MyBrainApp/Documentation/PHONE_RECORDING_REQUIREMENTS_2026_11_25.md>). The historical draft below is superseded where it differs.

23 November 2026 · Confirmed-portion design draft; required typed addendum pending. The owner requested a WhatsApp-style recording experience with **Save in place of Send**. These are proposed Jot behaviours, not implemented controls or tested recordings.

| Control | Required behaviour |
| --- | --- |
| Record | Tap starts hands-free/locked recording. Optional hold-to-record also works. Show the recorded duration and waveform. |
| Hold / lock | Swipe up while holding to lock; a tap Lock alternative is also available. Releasing an unlocked hold pauses the draft; it never sends, saves or discards it. |
| Pause / Resume | Freeze capture/duration, play or scrub the paused preview, then Resume the same draft. Paused time is excluded. |
| Save icon | Replaces Send. From recording or pause, explicitly ends/finalises and saves the audio. |
| Discard | Trash remains available after pausing. Trash or slide-to-cancel pauses first and asks for confirmation; nothing is silently removed. |

The main row stays **Discard · Pause/Resume · Save**. Save can use the existing finalise-and-save pipeline. There is no inferred fourth permanent Stop button; whether a separate “end without saving” action is wanted remains unconfirmed. Save failure keeps the draft available for retry. Paused/live audio cannot yet be claimed recoverable or resumable after an app restart.

The same controls must work with VoiceOver, large text and simple taps. Holding or precise swiping must never be the only way to record or lock. Phone shortcuts first open this recorder; one-press recording from a shortcut remains a separate direct-start/Live Activity increment. Car and other hands-free experiences retain their own restricted controls.

**Visual reference:** sampled frames show hold/up-lock, locked recording with timer/waveform and trash/Pause/Send, then a paused playback/scrub view with Resume. Jot replaces Send with Save and confirms every discard. Save itself ends the recording; a distinct permanent Stop button is not inferred from “end it”. These owner requirements override WhatsApp’s sending/cancelling conventions.

**Required addendum:** the owner has chosen to type the intended additional narration. Those requirements are still pending and are not waived. Do not treat this draft as complete product scope or start implementation before incorporating them.

**Narration check:** the supplied clip’s audio is silent. This plan uses your typed instructions and the visible controls only; no additional spoken requirement was heard or inferred.

[Technical lifecycle, recovery and acceptance notes](VOICE_SHORTCUTS_PLAN.md#phone-recording-interaction-revision).

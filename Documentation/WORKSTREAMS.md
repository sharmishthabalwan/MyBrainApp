# Jot · work and review index

Updated 28 November 2026. Start here instead of searching the chat history. Separate branches contain separate working copies; they have not been merged into the live Jot app. No commits or pushes were created for these parallel increments.

**[Open the visual mission map](mission-map/index.html)** in your browser for milestones, architecture and branches. [Session efficiency report](SESSION_EFFICIENCY_REPORT.md) explains the usage findings and recommended workflow. The owner authorised bounded independent continuation on 25 November and deferred manual review to the evening; no schema/account/service changes are implied.

**[All screens by feature](screen-gallery/index.html)** brings the app’s available screenshots together, with explicit current/prototype/earlier labels.

**[Tonight’s consolidated review](EVENING_REVIEW_2026_11_25.md)** contains the screenshots and decisions in one place.

| Track | Current position | Your review entry point |
| --- | --- | --- |
| **Mobile design / UX** | Owner parked the MyMind redesign on 28 November. Keep existing UI; retained proposal is not active. Existing feature/storage boundaries remain intact. | [Visual proposal](mymind-mobile/index.html) · [Mapping and checkpoints](MYMIND_MOBILE_REDESIGN.md) |
| **CarPlay + Android Auto** | Car voice-flow foundation passed 25 simulated checks. Native CarPlay scene/app + widget extension build. Horizontal 5:3 Jot Car Preview passed a native Simulator UI journey with eight full-display screenshots; ready for visual review. Microphone off; real CarPlay-host/recording integration and eligibility remain unverified. Android car UI is not built. | [Open the horizontal screenshots](CARPLAY_LANDSCAPE_REVIEW.md) · [run instructions](CARPLAY_REVIEW_GUIDE.md) |
| **Photos + short videos** | Storage/settings foundation passed 22 checks. All four focused photo UI journeys now pass, including actual native picker transfer/save; isolated screenshot review is ready. Main-library integration remains pending; the clipped heading is now fixed and its focused regression passes. Defaults: ten photos per note, 60 seconds per video, both configurable. Video storage/player UI remains later. | [Photo screenshot review](</Users/mauve/.codex/worktrees/media-capture-plan/MyBrainApp/Documentation/MEDIA_PHOTO_UI_REVIEW.md>) |
| **Phone recording + shortcuts** | **28 November: one combined isolated preview passes seven UI journeys + 11 storage checks; [review its screenshots](UNIFIED_VOICE_REVIEW.md).** Owner clarified tap start, no lock, Pause/play/Resume, confirmed Delete and primary Save. Phone overlay passes four distinct fixture UI journeys, a waveform follow-up and 11 storage checks; ready for evening visual review. Native microphone paused playback remains unverified. S1 shortcut navigation passes two UI journeys and 13 state assertions. Native S2 Control Centre gallery/add/tap and closed-app opening now pass a final Simulator journey. Multiple-audio/automatic transcription remain a separate storage/queue proposal. | [Phone control screenshots](</Users/mauve/.codex/worktrees/voice-shortcuts-plan/MyBrainApp/Documentation/PHONE_RECORDING_IMPLEMENTATION_REVIEW.md>) · [Shortcut navigation](VOICE_SHORTCUT_NAVIGATION_REVIEW.md) · [Control Centre screenshots](CONTROL_CENTRE_REVIEW.md) · [Next storage/queue proposal](MULTI_AUDIO_AND_AUTOTRANSCRIPTION_PLAN.md) |
| **Data recovery / Obsidian** | Isolated latest-edit selector/journal ready: 51 recovery + 42 foundation checks. Not linked to live Obsidian files. | [Recovery review](RECOVERY_JOURNAL_REVIEW.md) |

## Talk about one feature independently

A Git branch stores code; a chat stores the discussion. The helper agents launched from this chat are not separate user-owned sidebar chats. Their branches alone do not give you a separate conversation.

Recommended arrangement: keep this chat for coordination and use a named chat per feature, attached to its **existing checkout**. Do not create another fresh worktree from the branch expecting uncommitted files to appear; these prototype files are still uncommitted. Do not run two writers on the same feature checkout. When handing a track to a new chat, finish its current agent checkpoint first, then pass its review and the matching folder below.

| Suggested chat | Existing feature checkout | Branch |
| --- | --- | --- |
| Jot — CarPlay | `/Users/mauve/.codex/worktrees/car-capture-feasibility/MyBrainApp` | `codex/car-capture-feasibility` |
| Jot — Photos & videos | `/Users/mauve/.codex/worktrees/media-capture-plan/MyBrainApp` | `codex/media-capture-plan` |
| Jot — Voice recording | `/Users/mauve/.codex/worktrees/voice-shortcuts-plan/MyBrainApp` | `codex/voice-shortcuts-plan` |

Start the separate chat with this handoff text, substituting the chosen feature:

> Continue only the chosen Jot feature in its existing checkout listed in Documentation/WORKSTREAMS.md in the original project. Read its latest review and current canonical AGENTS.md in the original project. Preserve all uncommitted files. First report what is implemented, what I can actually open/test, and what remains blocked. Do not start another agent/checkout or merge, commit, push or change accounts. Do not edit while the prior feature agent still owns the checkpoint.

No separate sidebar chats have been created by this index. [Codex worktree guidance](https://learn.chatgpt.com/docs/environments/git-worktrees) explains independent chats/checkouts; avoid moving or replacing existing uncommitted work merely to organise conversations.

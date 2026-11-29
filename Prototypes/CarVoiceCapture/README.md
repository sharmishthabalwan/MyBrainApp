# Isolated car voice-capture prototype

**Current visual review:** [Jot Car Preview screens, one run guide and actual remaining gates](../../Documentation/CARPLAY_UI_REVIEW.md).

See [short review](../../Documentation/CAR_VOICE_CAPTURE_REVIEW.md) and [scope, evidence and next gates](../../Documentation/CAR_VOICE_CAPTURE_PLAN.md).

This is a tested coordinator/adapter contract, not a microphone implementation, native car app, recognizer or offline LLM. All commands in the checks are simulated. The synthetic backend generates disposable WAV audio; no personal recordings are read. The source is not linked into the live application.

```sh
python3 Prototypes/CarVoiceCapture/run_checks.py
```

Do not bypass `CarVoiceCapability` gates. `categoryApproved` means the exact recording use case is permitted, not merely that any car entitlement is present. The trusted adapter must verify local prompt and offline-command availability, stop owned resources on errors, preserve original audio until durable note commit, and make save idempotent by capture ID. Pause stops note content; hands-free Resume needs a separately validated command listener, so microphone-off must not be claimed. Discard only follows an explicit affirmative response and may never delete saved notes. Persistent restart recovery and actual car behaviour need later integration tests.

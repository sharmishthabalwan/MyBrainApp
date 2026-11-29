# S1 voice-shortcut overlay

25 November 2026 · Opens the ready recorder; no microphone work in OpenIntent. Current source app remains unchanged. Read the original checkout's Documentation/VOICE_SHORTCUT_NAVIGATION_REVIEW.md for screenshots and limitations.

```sh
python3 Prototypes/VoiceShortcuts/prepare_preview.py --source '/Users/mauve/Library/Mobile Documents/iCloud~md~obsidian/Documents/MyBrainApp'
```

The returned private temporary project uses local.mybrainapp.shortcutharness and its own App Group. Build scheme MyBrainApp. The retained verified copy is /private/tmp/MyBrainApp-VoiceShortcut-eewrifev. SHORTCUT_COPY_INVENTORY.json records hashes; app model copied unchanged. Only temporary app entry/routing/readiness exposure and RecordingView's optional autoStart parameter are patched. Home default stays true; shortcut routes false.

Navigation checks can run without Simulator:

```sh
swiftc -module-cache-path /private/tmp/JotVoiceModuleCache Prototypes/VoiceShortcuts/VoiceCaptureNavigation.swift Prototypes/VoiceShortcuts/NavigationChecks.swift -o /private/tmp/JotVoiceNavigationChecks
/private/tmp/JotVoiceNavigationChecks
```

VoiceShortcutUITests calls the real intent body through DEBUG-only fixture bridges, not the system gallery. Use full-display screenshots. Two UI journeys, 13 navigation assertions and iOS18 component type-check passed. No actual hardware/Siri/locked-device acceptance. Control Centre and direct-start recording are later scopes. No root app/schema/account changes or commits.

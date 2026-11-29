# S2 · native Control Centre entry

A real WidgetKit ControlWidget extension uses S1's OpenJotVoiceCapture intent. The intent sources belong to both app and extension; AppShortcutsProvider is excluded from the extension with JOT_CONTROL_EXTENSION. There is no second recorder, microphone work, library writer, shared recording-state database or new App Group in the control.

Prepare S1 from the existing VoiceShortcuts overlay first, then:

```sh
python3 Prototypes/ControlCentre/add_control.py --s1-preview /private/tmp/MyBrainApp-VoiceShortcut-eewrifev
```

The returned project is a new temporary source copy, not a Git worktree. App: local.mybrainapp.controlharness; extension: local.mybrainapp.controlharness.controls. Run scheme MyBrainApp. The source app/model are untouched. CONTROL_COPY_INVENTORY.json records provenance and hashes. The installer refuses live projects and never rewrites S1's retained preview.

ControlCentreUITests checks the actual SpringBoard gallery and placed button, not a hand-drawn in-app mock. Only the disposable Simulator's Control Centre is configured. Physical-device, locked-device, Siri and Action Button setup remain separate acceptance gates. Direct-start recording/Live Activity is outside S2.

Current screenshots and evidence: original checkout Documentation/CONTROL_CENTRE_REVIEW.md. No commit/push, account change, dependency or model download.

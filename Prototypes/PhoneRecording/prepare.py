#!/usr/bin/env python3
"""Prepare a disposable recording harness from current sources; never alter source checkout."""
import argparse, hashlib, json, shutil, subprocess
from pathlib import Path
parser = argparse.ArgumentParser()
parser.add_argument('--source', type=Path, required=True)
parser.add_argument('--destination', type=Path, required=True)
a = parser.parse_args()
source, destination = a.source.resolve(), a.destination.resolve()
if destination.exists() or destination == source or source in destination.parents:
    parser.error('destination must be a new directory outside source')
overlay = Path(__file__).resolve().parent
manifest = {'source': str(source), 'sourceGitHead': subprocess.check_output(['git', '-C', str(source), 'rev-parse', 'HEAD'], text=True).strip(), 'bundleID': 'local.mybrainapp.recordingharness', 'inputs': {}}
for folder in ('App', 'Tests', 'MyBrainApp.xcodeproj'):
    for path in sorted((source / folder).rglob('*')):
        if path.is_file() and not any(part in ('xcuserdata', '.DS_Store') for part in path.parts):
            relative = path.relative_to(source)
            target = destination / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, target)
            manifest['inputs'][str(relative)] = hashlib.sha256(path.read_bytes()).hexdigest()
for name in ('RecordingController.swift', 'RecordingView.swift'):
    shutil.copy2(overlay / name, destination / 'App/iOS' / name)
shutil.copy2(overlay / 'PhoneRecordingUITests.swift', destination / 'Tests/UITests/RecordingUITests.swift')
for path in destination.rglob('*'):
    if path.is_file() and path.suffix in ('.swift', '.plist', '.entitlements', '.pbxproj'):
        original = path.read_text()
        revised = original.replace('local.mybrainapp.preview', 'local.mybrainapp.recordingharness')
        if revised != original: path.write_text(revised)
manifest['overlays'] = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in overlay.iterdir() if p.is_file()}
manifest['outputs'] = {str(p.relative_to(destination)): hashlib.sha256(p.read_bytes()).hexdigest() for p in destination.rglob('*') if p.is_file()}
(destination / 'HARNESS_INPUTS.json').write_text(json.dumps(manifest, indent=2) + '\n')
print(destination)

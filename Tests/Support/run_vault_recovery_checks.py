"""Run isolated recovery checks, including abrupt subprocess exits. No live library access."""
from pathlib import Path
import argparse
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument('--ios-typecheck', action='store_true')
args = parser.parse_args()
root = Path(__file__).resolve().parents[2]
sources = [str(root / ('App/Interoperability/' + name + '.swift')) for name in
           ('VaultDocument', 'VaultPlanner', 'VaultRecovery', 'VaultJournal')]
with tempfile.TemporaryDirectory(prefix='JotRecoveryChecks-', dir='/private/tmp') as directory:
    build = Path(directory)
    common = ['xcrun', 'swiftc', '-swift-version', '6', '-warnings-as-errors']
    subprocess.run(common + ['-module-cache-path', str(build / 'MacCache')] + sources +
                   [str(root / 'Tests/Interoperability/VaultRecoveryChecks.swift'), '-o', str(build / 'checks')], check=True)
    if args.ios_typecheck:
        sdk = subprocess.check_output(['xcrun', '--sdk', 'iphonesimulator', '--show-sdk-path'], text=True).strip()
        subprocess.run(common + ['-module-cache-path', str(build / 'iOSCache'), '-target',
                                'arm64-apple-ios18.0-simulator', '-sdk', sdk,
                                '-parse-as-library', '-typecheck'] + sources, check=True)
        print('PASS iOS 18 recovery source typecheck', flush=True)
    subprocess.run([str(build / 'checks')], check=True)

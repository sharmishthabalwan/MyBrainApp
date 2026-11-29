"""Compile and run isolated media fixtures; never opens the app library."""
from pathlib import Path
import subprocess
import tempfile
import argparse

parser = argparse.ArgumentParser()
parser.add_argument("--example-output", type=Path)
args = parser.parse_args()
root = Path(__file__).resolve().parent
with tempfile.TemporaryDirectory(prefix="MediaFoundationBuild-", dir="/private/tmp") as temp:
    build = Path(temp)
    sources = [str(root / name) for name in ("MediaTypes.swift", "PhotoStore.swift", "MediaSettings.swift")]
    common = ["xcrun", "swiftc", "-swift-version", "6", "-warnings-as-errors"]
    subprocess.run(common + ["-target", "arm64-apple-macosx15.0", "-module-cache-path", str(build / "MacCache")] + sources + [str(root / "Checks.swift"), "-o", str(build / "checks")], check=True)
    sdk = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"], text=True).strip()
    subprocess.run(common + ["-module-cache-path", str(build / "iOSCache"), "-target", "arm64-apple-ios18.0-simulator", "-sdk", sdk, "-parse-as-library", "-typecheck"] + sources, check=True)
    print("PASS iOS 18 minimum-target foundation source typecheck", flush=True)
    command = [str(build / "checks")]
    if args.example_output:
        command.append(str(args.example_output.resolve()))
    subprocess.run(command, check=True)
    crash = build / "ProcessRestart"
    ended = subprocess.run([str(build / "checks"), "--terminate", str(crash)])
    if ended.returncode != 77:
        raise RuntimeError("Expected injected abrupt termination after snapshot publication")
    subprocess.run([str(build / "checks"), "--resume", str(crash)], check=True)
    print("PASS separate-process abrupt termination and ten-photo recovery with original IDs/bytes", flush=True)

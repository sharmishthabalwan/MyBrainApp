"""Compile the isolated car voice coordinator and run synthetic backend checks."""
from pathlib import Path
import subprocess
import tempfile
root = Path(__file__).resolve().parent
with tempfile.TemporaryDirectory(prefix="JotCarVoiceBuild-", dir="/private/tmp") as temporary:
    build = Path(temporary)
    sources = [str(root / "CarVoiceCaptureCoordinator.swift")]
    subprocess.run(["xcrun", "swiftc", "-swift-version", "6", "-warnings-as-errors",
                    "-module-cache-path", str(build / "cache"), *sources,
                    str(root / "CarVoiceCaptureChecks.swift"), "-o", str(build / "checks")], check=True)
    subprocess.run([str(build / "checks")], check=True)
    sdk = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"], text=True).strip()
    subprocess.run(["xcrun", "swiftc", "-swift-version", "6", "-warnings-as-errors", "-parse-as-library", "-typecheck",
                    "-module-cache-path", str(build / "ios-cache"), "-target", "arm64-apple-ios18.0-simulator",
                    "-sdk", sdk, *sources], check=True)
    print("PASS iOS 18 source type-check; no app/car/permission integration")

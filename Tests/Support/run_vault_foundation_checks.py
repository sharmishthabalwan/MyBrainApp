"""Compile/test the unlinked vault foundation without opening any app database."""
import argparse
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--example-output", type=Path)
parser.add_argument("--ios-typecheck", action="store_true")
args = parser.parse_args()
root = Path(__file__).resolve().parents[2]
with tempfile.TemporaryDirectory(prefix="JotVaultFoundation-", dir="/private/tmp") as temporary:
    build = Path(temporary)
    subprocess.run([
        "xcrun", "swiftc", "-swift-version", "6", "-warnings-as-errors",
        "-module-cache-path", str(build / "ModuleCache"),
        str(root / "App/Interoperability/VaultDocument.swift"),
        str(root / "App/Interoperability/VaultPlanner.swift"),
        str(root / "Tests/Interoperability/VaultFoundationChecks.swift"),
        "-o", str(build / "checks"),
    ], check=True)
    if args.ios_typecheck:
        sdk = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"], text=True).strip()
        subprocess.run([
            "xcrun", "swiftc", "-swift-version", "6", "-warnings-as-errors",
            "-module-cache-path", str(build / "iOSModuleCache"),
            "-target", "arm64-apple-ios18.0-simulator", "-sdk", sdk,
            "-parse-as-library", "-typecheck",
            str(root / "App/Interoperability/VaultDocument.swift"),
            str(root / "App/Interoperability/VaultPlanner.swift"),
        ], check=True)
        print("PASS iOS 18 minimum-target source typecheck", flush=True)
    command = [str(build / "checks")]
    if args.example_output:
        command.append(str(args.example_output.resolve()))
    subprocess.run(command, check=True)

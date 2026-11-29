"""Copy the current project for testing with its own Simulator sandbox and App Group."""
import json
from pathlib import Path
import shutil
import tempfile

SOURCE = Path(__file__).resolve().parents[2]
ROOT = Path(tempfile.mkdtemp(prefix="MyBrainApp-TranscriptionHarness-", dir="/private/tmp"))
for name in ("App", "Tests", "MyBrainApp.xcodeproj"):
    shutil.copytree(SOURCE / name, ROOT / name,
                    ignore=shutil.ignore_patterns("xcuserdata", ".DS_Store"))

for file in ROOT.rglob("*"):
    if file.is_file() and file.suffix in {".swift", ".plist", ".entitlements", ".pbxproj", ".xcscheme"}:
        contents = file.read_text()
        updated = contents.replace("local.mybrainapp.preview", "local.mybrainapp.transcriptionharness")
        if updated != contents:
            file.write_text(updated)

print(json.dumps({"root": str(ROOT)}))

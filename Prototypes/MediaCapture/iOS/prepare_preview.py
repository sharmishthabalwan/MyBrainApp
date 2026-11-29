"""Create an isolated copy of current app sources plus this branch's narrow media overlay."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--source", type=Path, required=True)
args = parser.parse_args()
source = args.source.resolve()
overlay = Path(__file__).resolve().parents[1]
root = Path(tempfile.mkdtemp(prefix="MyBrainApp-MediaPreview-", dir="/private/tmp"))
inventory = {}
for name in ("App", "Tests", "MyBrainApp.xcodeproj"):
    shutil.copytree(source / name, root / name, ignore=shutil.ignore_patterns("xcuserdata", ".DS_Store"))
    for path in (source / name).rglob("*"):
        if path.is_file() and "xcuserdata" not in path.parts and path.name != ".DS_Store":
            inventory[str(path.relative_to(source))] = hashlib.sha256(path.read_bytes()).hexdigest()
for path in root.rglob("*"):
    if path.is_file() and path.suffix in {".swift", ".plist", ".entitlements", ".pbxproj", ".xcscheme"}:
        text = path.read_text().replace("local.mybrainapp.preview", "local.mybrainapp.mediaharness")
        path.write_text(text)
files = [overlay / name for name in ("MediaTypes.swift", "PhotoStore.swift", "MediaSettings.swift")]
files += [overlay / "iOS" / name for name in ("MediaPreviewModel.swift", "MediaPreviewViews.swift")]
target = root / "App/MediaPreview"; target.mkdir()
for path in files:
    shutil.copyfile(path, target / path.name)
entry = root / "App/iOS/MyBrainApp.swift"
entry.write_text('import SwiftUI\n\n@main struct MyBrainApp: App { var body: some Scene { WindowGroup { MediaPreviewRoot().preferredColorScheme(.light) } } }\n')
shutil.copyfile(overlay / "iOS/MediaPreviewUITests.swift", root / "Tests/UITests/MediaPreviewUITests.swift")
project = root / "MyBrainApp.xcodeproj/project.pbxproj"
text = project.read_text()
refs, app_builds = [], []
for index, path in enumerate(files):
    ref = f"B900000000000000{index:08X}"; build = f"B901000000000000{index:08X}"
    refs += [f'{ref} = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "App/MediaPreview/{path.name}"; sourceTree = "<group>"; }};', f'{build} = {{isa = PBXBuildFile; fileRef = {ref}; }};']
    app_builds.append(build)
test_ref, test_build = "B900000000000000000000FF", "B901000000000000000000FF"
refs += [f'{test_ref} = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "Tests/UITests/MediaPreviewUITests.swift"; sourceTree = "<group>"; }};', f'{test_build} = {{isa = PBXBuildFile; fileRef = {test_ref}; }};']
text = text.replace("objects = {", "objects = {\n" + "\n".join(refs), 1)
text = text.replace("000000000000000000000007 = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (", "000000000000000000000007 = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (" + ", ".join(app_builds) + ", ", 1)
# Resolve the actual UI-test sources phase from the target instead of assuming a stale ID.
match = re.search(r'([A-Fa-f0-9]{24}) = \{isa = PBXNativeTarget;[^\n]*name = MyBrainAppUITests;', text)
assert match, "UI test target not found"
phases = re.search(r'buildPhases = \(([^)]+)\)', match.group(0)).group(1)
source_phase = next(phase.strip() for phase in phases.split(",") if re.search(re.escape(phase.strip()) + r' = \{isa = PBXSourcesBuildPhase;', text))
pattern = source_phase + " = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ("
assert pattern in text; text = text.replace(pattern, pattern + test_build + ", ", 1)
text = text.replace('INFOPLIST_KEY_CFBundleDisplayName = Jot;', 'INFOPLIST_KEY_CFBundleDisplayName = "Jot Media Preview";')
project.write_text(text)
(root / "MEDIA_COPY_INVENTORY.json").write_text(json.dumps({"source": str(source), "source_hashes": inventory, "overlay_hashes": {str(p.relative_to(overlay)): hashlib.sha256(p.read_bytes()).hexdigest() for p in files + [overlay / "iOS/MediaPreviewUITests.swift", overlay / "iOS/prepare_preview.py"]}, "entry_replaced": "App/iOS/MyBrainApp.swift", "bundle": "local.mybrainapp.mediaharness", "model": "current copied model unchanged; preview does not open Core Data"}, indent=2))
print(json.dumps({"root": str(root)}))

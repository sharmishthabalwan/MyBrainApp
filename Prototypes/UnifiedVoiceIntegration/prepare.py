"""Combine the approved recording/S1/S2 overlays in an isolated current-source preview."""
import argparse,hashlib,json,re,shutil,subprocess,sys
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('--source',type=Path,required=True);p.add_argument('--prototypes',type=Path,default=Path(__file__).resolve().parents[1]);a=p.parse_args()
source=a.source.resolve();prototypes=a.prototypes.resolve()
def prepare(script,*args):return Path(json.loads(subprocess.check_output([sys.executable,str(script),*map(str,args)],text=True))['root'])
s1=prepare(prototypes/'VoiceShortcuts/prepare_preview.py','--source',source)
root=prepare(prototypes/'ControlCentre/add_control.py','--s1-preview',s1)
# Resolve the app target's source phase explicitly; never rely on object order.
pbx=root/'MyBrainApp.xcodeproj/project.pbxproj';project=pbx.read_text()
app=re.search(r'[A-Fa-f0-9]{24} = \{isa = PBXNativeTarget;[^\n]*name = MyBrainApp;',project).group(0)
phases=re.search(r'buildPhases = \(([^)]+)\)',app).group(1).split(',')
phase=next(x.strip() for x in phases if re.search(re.escape(x.strip())+r' = \{isa = PBXSourcesBuildPhase;',project))
needle=phase+' = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ('
refs=[f'B951000000000000{i:08X}' for i in range(3)]
line=next(x for x in project.splitlines() if x.startswith(needle))
missing=[x for x in refs if x not in line]
if missing:project=project.replace(needle,needle+', '.join(missing)+', ',1)
pbx.write_text(project)
phone=prototypes/'PhoneRecording'
assert 'autoStart: Bool = true' in (phone/'RecordingView.swift').read_text()
for n in ['RecordingController.swift','RecordingView.swift']:shutil.copy2(phone/n,root/'App/iOS'/n)
shutil.copy2(phone/'PhoneRecordingUITests.swift',root/'Tests/UITests/RecordingUITests.swift')
for f in root.rglob('*'):
 if f.is_file() and f.suffix in {'.swift','.plist','.entitlements','.pbxproj','.xcscheme'}:
  s=f.read_text();f.write_text(s.replace('local.mybrainapp.controlharness','local.mybrainapp.unifiedvoice').replace('Jot Control Preview','Jot Voice Preview'))
t=root/'Tests/UITests/VoiceShortcutUITests.swift';s=t.read_text()
s=s.replace('XCTAssertFalse(app.buttons["stopRecordingButton"].exists)','XCTAssertFalse(app.buttons["stopRecordingButton"].exists)\n        XCTAssertFalse(app.buttons["pauseResumeRecordingButton"].exists)')
s=s.replace('shot("Control-03-Ready-recorder")','''shot("Control-03-Ready-recorder")
        app.buttons["startRecordingButton"].tap()
        XCTAssertTrue(app.buttons["pauseResumeRecordingButton"].waitForExistence(timeout: 8))
        shot("Unified-01-Record-from-control")
        app.buttons["pauseResumeRecordingButton"].tap()
        XCTAssertTrue(app.buttons["playPausedRecordingButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["recordingStatus"].label.hasPrefix("Paused"))
        shot("Unified-02-Paused-from-control")
        app.buttons["saveRecordingButton"].tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(rows.count, 1)
        shot("Unified-03-One-saved-note")''')
t.write_text(s)
manifest={'source':str(source),'s1_prepared':str(s1),'bundle':'local.mybrainapp.unifiedvoice','model':'V6 unchanged','control_provenance':json.loads((root/'CONTROL_COPY_INVENTORY.json').read_text()),'overlay_hashes':{str(x.relative_to(prototypes)):hashlib.sha256(x.read_bytes()).hexdigest() for folder in ['VoiceShortcuts','ControlCentre','PhoneRecording'] for x in (prototypes/folder).iterdir() if x.is_file()},'combined_sources':{str(x.relative_to(root)):hashlib.sha256(x.read_bytes()).hexdigest() for folder in ['App/iOS','App/VoiceShortcut','App/ControlPreview','Tests/UITests'] for x in (root/folder).glob('*.swift')}}
(root/'UNIFIED_VOICE_INVENTORY.json').write_text(json.dumps(manifest,indent=2));print(json.dumps({'root':str(root)}))

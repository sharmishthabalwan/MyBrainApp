"""Overlay current app sources in a private Simulator copy; never merge this branch's older app."""
import argparse,hashlib,json,re,shutil,tempfile
from pathlib import Path
parser=argparse.ArgumentParser();parser.add_argument('--source',type=Path,required=True);args=parser.parse_args()
source=args.source.resolve();overlay=Path(__file__).resolve().parent
root=Path(tempfile.mkdtemp(prefix='MyBrainApp-VoiceShortcut-',dir='/private/tmp'))
inventory={}
for name in ('App','Tests','MyBrainApp.xcodeproj'):
 shutil.copytree(source/name,root/name,ignore=shutil.ignore_patterns('xcuserdata','.DS_Store'))
 for p in (source/name).rglob('*'):
  if p.is_file() and 'xcuserdata' not in p.parts and p.name!='.DS_Store':inventory[str(p.relative_to(source))]=hashlib.sha256(p.read_bytes()).hexdigest()
for p in root.rglob('*'):
 if p.is_file() and p.suffix in {'.swift','.plist','.entitlements','.pbxproj','.xcscheme'}:
  s=p.read_text();p.write_text(s.replace('local.mybrainapp.preview','local.mybrainapp.shortcutharness'))
target=root/'App/VoiceShortcut';target.mkdir()
files=['VoiceCaptureNavigation.swift','VoiceCaptureRouter.swift','OpenJotVoiceCapture.swift']
for name in files:shutil.copy2(overlay/name,target/name)
p=root/'App/iOS/LibraryStore.swift';s=p.read_text();assert 'private var isRecoveringAudio = false' in s;s=s.replace('private var isRecoveringAudio = false','@Published private(set) var isRecoveringAudio = false');p.write_text(s)
p=root/'App/iOS/LibraryView.swift';s=p.read_text();s=s.replace('struct LibraryView: View {','''struct LibraryView: View {
    @Environment(\\.scenePhase) private var shortcutScenePhase
    @ObservedObject private var shortcutRouter = VoiceCaptureRouter.shared

    private func deliverShortcut() {
        guard shortcutRouter.requestID != nil else { return }
        let ready = store.isReady && shortcutRouter.startupFinished && !store.isRecoveringAudio
            && store.audioVault != nil && store.audioRecoveryError == nil
        let result = shortcutRouter.resolve(active: shortcutScenePhase == .active, ready: ready,
            anotherSheet: showingEditor || showingFilters || showingBackups,
            recorderPresented: recordingRoute != nil)
        if result == .showRecorder { recordingRoute = RecordingRoute(autoStart: false, draft: store.recoveredRecordings.first) }
    }
''',1)
needle='''            .sheet(item: $recordingRoute) { route in
                if let vault = store.audioVault { RecordingView(store: store, vault: vault, recovery: route.draft) }
            }''';assert needle in s
s=s.replace('private struct RecordingRoute: Identifiable {', 'private struct RecordingRoute: Identifiable {\n    var autoStart = true')
s=s.replace(needle,needle.replace('recovery: route.draft)', 'recovery: route.draft, autoStart: route.autoStart)')+'''
            .onReceive(shortcutRouter.$requestID) { request in
                if request != nil { Task { @MainActor in deliverShortcut() } }
            }
            .onChange(of: shortcutRouter.startupFinished) { _, _ in deliverShortcut() }
            .onChange(of: store.isReady) { _, _ in deliverShortcut() }
            .onChange(of: store.isRecoveringAudio) { _, _ in deliverShortcut() }
            .onChange(of: shortcutScenePhase) { _, _ in deliverShortcut() }
            .onChange(of: showingEditor) { _, _ in deliverShortcut() }
            .onChange(of: showingFilters) { _, _ in deliverShortcut() }
            .onChange(of: showingBackups) { _, _ in deliverShortcut() }
''',1);p.write_text(s)
p=root/'App/iOS/MyBrainApp.swift';s=p.read_text().replace('struct MyBrainApp: App {','''struct MyBrainApp: App {
    @ObservedObject private var shortcutRouter = VoiceCaptureRouter.shared
    @State private var selectedTab = 0''',1).replace('TabView {','TabView(selection: $selectedTab) {',1)
s=s.replace('.tabItem { Label("All", image: "tab-all") }','.tabItem { Label("All", image: "tab-all") }.tag(0)')
s=s.replace('.tabItem { Label("Areas", image: "tab-areas") }','.tabItem { Label("Areas", image: "tab-areas") }.tag(1)')
s=s.replace('.tabItem { Label("Insights", image: "tab-insights") }','.tabItem { Label("Insights", image: "tab-insights") }.tag(2)')
s=s.replace('.task { await store.load() }','''
            .onReceive(shortcutRouter.$requestID) { request in if request != nil { selectedTab = 0 } }
            .safeAreaInset(edge: .top) {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--shortcut-test-controls") {
                    Button("Test shortcut (microphone stays off)") {
                        Task { _ = try? await OpenJotVoiceCapture().perform() }
                    }.accessibilityIdentifier("invokeVoiceIntent")
                }
                #endif
            }
            .task {
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--shortcut-open-on-launch") {
                    _ = try? await OpenJotVoiceCapture().perform()
                }
                #endif
                await store.load()
                shortcutRouter.finishStartup()
            }''',1);p.write_text(s)
p=root/'App/iOS/RecordingView.swift';s=p.read_text();assert 'startsOnOpen = recovery == nil' in s
s=s.replace('recovery: AudioDraft? = nil) {','recovery: AudioDraft? = nil, autoStart: Bool = true) {').replace('startsOnOpen = recovery == nil','startsOnOpen = autoStart && recovery == nil');p.write_text(s)
test=root/'Tests/UITests/VoiceShortcutUITests.swift';shutil.copy2(overlay/test.name,test)
p=root/'MyBrainApp.xcodeproj/project.pbxproj';s=p.read_text();refs=[];builds=[]
for i,name in enumerate(files+[test.name]):
 ref=f'B950000000000000{i:08X}';build=f'B951000000000000{i:08X}';path='App/VoiceShortcut/'+name if i<len(files) else 'Tests/UITests/'+name
 refs += [f'{ref} = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{path}"; sourceTree = "<group>"; }};',f'{build} = {{isa = PBXBuildFile; fileRef = {ref}; }};'];builds.append(build)
s=s.replace('objects = {','objects = {\n'+'\n'.join(refs),1)
for name,new in [('MyBrainApp',builds[:-1]),('MyBrainAppUITests',builds[-1:])]:
 match=re.search(r'[A-Fa-f0-9]{24} = \{isa = PBXNativeTarget;[^\n]*name = '+name+r';',s);assert match,name
 phases=re.search(r'buildPhases = \(([^)]+)\)',match.group(0)).group(1)
 phase=next(x.strip() for x in phases.split(',') if re.search(re.escape(x.strip())+r' = \{isa = PBXSourcesBuildPhase;',s))
 needle=phase+' = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (';assert needle in s;s=s.replace('private struct RecordingRoute: Identifiable {', 'private struct RecordingRoute: Identifiable {\n    var autoStart = true')
s=s.replace(needle,needle+', '.join(new)+', ',1)
s=s.replace('INFOPLIST_KEY_CFBundleDisplayName = Jot;','INFOPLIST_KEY_CFBundleDisplayName = "Jot Shortcut Preview";');p.write_text(s)
(root/'SHORTCUT_COPY_INVENTORY.json').write_text(json.dumps({'source':str(source),'source_hashes':inventory,'overlay_hashes':{n:hashlib.sha256((overlay/n).read_bytes()).hexdigest() for n in files+[test.name,'prepare_preview.py']},'bundle':'local.mybrainapp.shortcutharness','changed_only_in_copy':['App/iOS/MyBrainApp.swift','App/iOS/LibraryView.swift','App/iOS/LibraryStore.swift','App/iOS/RecordingView.swift','MyBrainApp.xcodeproj/project.pbxproj'],'model':'Current source model copied unchanged'},indent=2))
print(json.dumps({'root':str(root)}))

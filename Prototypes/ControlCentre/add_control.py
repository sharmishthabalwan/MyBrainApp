"""Add a stateless control only to an isolated S1 preview copy, never the live project."""
import argparse,hashlib,json,plistlib,re,shutil,tempfile
from pathlib import Path
p=argparse.ArgumentParser();p.add_argument('--s1-preview',type=Path,required=True);a=p.parse_args()
source=a.s1_preview.resolve();overlay=Path(__file__).resolve().parent
assert (source/'SHORTCUT_COPY_INVENTORY.json').is_file(),'An existing isolated S1 preview is required'
assert 'local.mybrainapp.shortcutharness' in (source/'MyBrainApp.xcodeproj/project.pbxproj').read_text()
root=Path(tempfile.mkdtemp(prefix='MyBrainApp-ControlPreview-',dir='/private/tmp'))
for name in ('App','Tests','MyBrainApp.xcodeproj'):
 shutil.copytree(source/name,root/name,ignore=shutil.ignore_patterns('xcuserdata','.DS_Store'))
for f in root.rglob('*'):
 if f.is_file() and f.suffix in {'.swift','.plist','.entitlements','.pbxproj','.xcscheme'}:
  f.write_text(f.read_text().replace('local.mybrainapp.shortcutharness','local.mybrainapp.controlharness').replace('Jot Shortcut Preview','Jot Control Preview'))
target=root/'App/ControlPreview';target.mkdir();shutil.copy2(overlay/'JotCaptureControl.swift',target/'JotCaptureControl.swift')
p=root/'App/VoiceShortcut/OpenJotVoiceCapture.swift';s=p.read_text();assert 'struct JotVoiceShortcuts:' in s;s=s.replace('struct JotVoiceShortcuts:','#if !JOT_CONTROL_EXTENSION\nstruct JotVoiceShortcuts:',1)+'\n#endif\n';p.write_text(s)
plistlib.dump({'NSExtension':{'NSExtensionPointIdentifier':'com.apple.widgetkit-extension'}},(target/'Info.plist').open('wb'))
p=root/'MyBrainApp.xcodeproj/project.pbxproj';s=p.read_text();objects=[]
def ident(key):return hashlib.sha256(('jot-control/'+key).encode()).hexdigest()[:24].upper()
def obj(key,body):
 i=ident(key);assert i not in s;objects.append(f'{i} = {{ {body} }};');return i
product=obj('product','isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; path = JotCaptureControl.appex; sourceTree = BUILT_PRODUCTS_DIR;')
builds=[]
for path in ['App/ControlPreview/JotCaptureControl.swift','App/VoiceShortcut/OpenJotVoiceCapture.swift','App/VoiceShortcut/VoiceCaptureRouter.swift','App/VoiceShortcut/VoiceCaptureNavigation.swift']:
 r=obj('ref/'+path,f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{path}"; sourceTree = "<group>";');builds.append(obj('build/'+path,f'isa = PBXBuildFile; fileRef = {r};'))
phase=obj('sources','isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ('+', '.join(builds)+'); runOnlyForDeploymentPostprocessing = 0;')
configs=[]
for name in ['Debug','Release']:
 settings='SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = 18.0; SWIFT_VERSION = 5.0; CODE_SIGN_STYLE = Automatic; DEVELOPMENT_TEAM = ""; "CODE_SIGN_IDENTITY[sdk=iphonesimulator*]" = "-"; SUPPORTED_PLATFORMS = "iphoneos iphonesimulator"; TARGETED_DEVICE_FAMILY = 1; PRODUCT_NAME = "$(TARGET_NAME)"; GENERATE_INFOPLIST_FILE = YES; CURRENT_PROJECT_VERSION = 1; MARKETING_VERSION = 0.1.0; PRODUCT_BUNDLE_IDENTIFIER = local.mybrainapp.controlharness.controls; INFOPLIST_FILE = App/ControlPreview/Info.plist; INFOPLIST_KEY_CFBundleDisplayName = "Jot recorder"; APPLICATION_EXTENSION_API_ONLY = YES; SKIP_INSTALL = YES; SWIFT_ACTIVE_COMPILATION_CONDITIONS = "$(inherited) JOT_CONTROL_EXTENSION"; LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks";'
 configs.append(obj('config/'+name,f'isa = XCBuildConfiguration; buildSettings = {{ {settings} }}; name = {name};'))
config=obj('configs','isa = XCConfigurationList; buildConfigurations = ('+', '.join(configs)+'); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
extension=obj('target',f'isa = PBXNativeTarget; buildConfigurationList = {config}; buildPhases = ({phase}); buildRules = (); dependencies = (); name = JotCaptureControl; productName = JotCaptureControl; productReference = {product}; productType = "com.apple.product-type.app-extension";')
dep=obj('dependency',f'isa = PBXTargetDependency; target = {extension};')
embedfile=obj('embedfile',f'isa = PBXBuildFile; fileRef = {product}; settings = {{ ATTRIBUTES = (CodeSignOnCopy, RemoveHeadersOnCopy); }};')
embed=obj('embed',f'isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = ""; dstSubfolderSpec = 13; files = ({embedfile}); name = "Embed Jot Control"; runOnlyForDeploymentPostprocessing = 0;')
app=re.search(r'[A-Fa-f0-9]{24} = \{isa = PBXNativeTarget;[^\n]*name = MyBrainApp;',s);assert app
old=app.group(0);new=re.sub(r'buildPhases = \(',f'buildPhases = ({embed}, ',old,count=1);new=re.sub(r'dependencies = \(',f'dependencies = ({dep}, ',new,count=1);s=s.replace(old,new,1)
proj=re.search(r'[A-Fa-f0-9]{24} = \{isa = PBXProject;[^\n]+',s);old=proj.group(0);new=old.replace('targets = (',f'targets = ({extension}, ',1);s=s.replace(old,new,1)
group=re.search(r'productRefGroup = ([A-Fa-f0-9]{24});',new).group(1);pattern=group+r' = \{isa = PBXGroup;[^\n]+';g=re.search(pattern,s);assert g;s=s.replace(g.group(0),g.group(0).replace('children = (',f'children = ({product}, ',1),1)
s=s.replace('objects = {','objects = {\n'+'\n'.join(objects),1);p.write_text(s)
t=root/'Tests/UITests/VoiceShortcutUITests.swift';t.write_text(t.read_text()+'\n'+(overlay/'ControlCentreUITests.swift').read_text())
manifest={'s1_source':str(source),'root_source_inventory':json.loads((source/'SHORTCUT_COPY_INVENTORY.json').read_text()),'overlay_hashes':{f.name:hashlib.sha256(f.read_bytes()).hexdigest() for f in overlay.iterdir() if f.is_file()},'bundle':'local.mybrainapp.controlharness','extension':'local.mybrainapp.controlharness.controls','microphone':'No new permission or recording in extension; same foreground OpenIntent','model':'Current copied V6 unchanged'}
(root/'CONTROL_COPY_INVENTORY.json').write_text(json.dumps(manifest,indent=2));print(json.dumps({'root':str(root)}))

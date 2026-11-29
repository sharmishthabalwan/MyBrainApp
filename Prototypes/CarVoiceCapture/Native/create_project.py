"""Generate the standalone native app/widget/UI-test project; no production files touched."""
from pathlib import Path
import hashlib, plistlib
root = Path(__file__).resolve().parent
project = root / 'JotCarPreview.xcodeproj'
project.mkdir(exist_ok=True)
def ident(s): return hashlib.sha256(s.encode()).hexdigest()[:24].upper()
objects=[]
def obj(key, contents):
 i=ident(key); objects.append(f'{i} = {{ {contents} }};'); return i
refs={}
paths=['Sources/CarPresentation.swift','Sources/PreviewModel.swift','Sources/CarPlayScene.swift','Sources/PreviewApp.swift','Widget/JotVoiceWidget.swift','UITests/CarPreviewUITests.swift','../CarVoiceCaptureCoordinator.swift']
for p in paths: refs[p]=obj('ref'+p,f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{p}"; sourceTree = "<group>";')
products={}
for name, ext, kind in [('JotCarPreview','app','wrapper.application'),('JotVoiceWidget','appex','wrapper.app-extension'),('JotCarPreviewUITests','xctest','wrapper.cfbundle')]:
 products[name]=obj('product'+name,f'isa = PBXFileReference; explicitFileType = "{kind}"; path = "{name}.{ext}"; sourceTree = BUILT_PRODUCTS_DIR;')
productGroup=obj('products','isa = PBXGroup; children = ('+', '.join(products.values())+'); name = Products; sourceTree = "<group>";')
mainGroup=obj('group','isa = PBXGroup; children = ('+', '.join(list(refs.values())+[productGroup])+'); sourceTree = "<group>";')
common='SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = 26.4; SWIFT_VERSION = 5.0; CODE_SIGN_STYLE = Automatic; DEVELOPMENT_TEAM = ""; "CODE_SIGN_IDENTITY[sdk=iphonesimulator*]" = "-"; SUPPORTED_PLATFORMS = "iphoneos iphonesimulator"; TARGETED_DEVICE_FAMILY = 1; PRODUCT_NAME = "$(TARGET_NAME)"; GENERATE_INFOPLIST_FILE = YES; CURRENT_PROJECT_VERSION = 1; MARKETING_VERSION = 0.1.0;'
def configs(name, extra):
 cs=[]
 for config in ['Debug','Release']:
  cs.append(obj(name+config,f'isa = XCBuildConfiguration; buildSettings = {{ {common} {extra} SWIFT_OPTIMIZATION_LEVEL = "'+('-Onone' if config=='Debug' else '-O')+f'"; }}; name = {config};'))
 return obj(name+'configs','isa = XCConfigurationList; buildConfigurations = ('+', '.join(cs)+'); defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug;')
def sources(name, files):
 build=[]
 for p in files: build.append(obj('build'+name+p,f'isa = PBXBuildFile; fileRef = {refs[p]};'))
 return obj(name+'sources','isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ('+', '.join(build)+'); runOnlyForDeploymentPostprocessing = 0;')
appfiles=['Sources/CarPresentation.swift','Sources/PreviewModel.swift','Sources/CarPlayScene.swift','Sources/PreviewApp.swift','../CarVoiceCaptureCoordinator.swift']
widgetfiles=['Sources/CarPresentation.swift','Widget/JotVoiceWidget.swift','../CarVoiceCaptureCoordinator.swift']
appconfig=configs('app','PRODUCT_BUNDLE_IDENTIFIER = local.jot.carpreview; INFOPLIST_FILE = Sources/Info.plist; INFOPLIST_KEY_CFBundleDisplayName = "Jot Car Preview"; INFOPLIST_KEY_UILaunchScreen_Generation = YES; LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks";')
widgetconfig=configs('widget','PRODUCT_BUNDLE_IDENTIFIER = local.jot.carpreview.widget; INFOPLIST_FILE = Widget/Info.plist; INFOPLIST_KEY_CFBundleDisplayName = "Jot Voice Preview"; APPLICATION_EXTENSION_API_ONLY = YES; SKIP_INSTALL = YES; LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks";')
testconfig=configs('test','PRODUCT_BUNDLE_IDENTIFIER = local.jot.carpreview.uitests; TEST_TARGET_NAME = JotCarPreview;')
appsource=sources('app',appfiles);widgetsource=sources('widget',widgetfiles);testsource=sources('test',['UITests/CarPreviewUITests.swift'])
widget=obj('widgettarget',f'isa = PBXNativeTarget; buildConfigurationList = {widgetconfig}; buildPhases = ({widgetsource}); buildRules = (); dependencies = (); name = JotVoiceWidget; productName = JotVoiceWidget; productReference = {products["JotVoiceWidget"]}; productType = "com.apple.product-type.app-extension";')
widgetdep=obj('widgetdep',f'isa = PBXTargetDependency; target = {widget};')
embedref=obj('embedwidget',f'isa = PBXBuildFile; fileRef = {products["JotVoiceWidget"]}; settings = {{ ATTRIBUTES = (CodeSignOnCopy, RemoveHeadersOnCopy); }};')
embed=obj('embedphase',f'isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = ""; dstSubfolderSpec = 13; files = ({embedref}); name = "Embed App Extensions"; runOnlyForDeploymentPostprocessing = 0;')
app=obj('apptarget',f'isa = PBXNativeTarget; buildConfigurationList = {appconfig}; buildPhases = ({appsource}, {embed}); buildRules = (); dependencies = ({widgetdep}); name = JotCarPreview; productName = JotCarPreview; productReference = {products["JotCarPreview"]}; productType = "com.apple.product-type.application";')
testdep=obj('testdep',f'isa = PBXTargetDependency; target = {app};')
test=obj('testtarget',f'isa = PBXNativeTarget; buildConfigurationList = {testconfig}; buildPhases = ({testsource}); buildRules = (); dependencies = ({testdep}); name = JotCarPreviewUITests; productName = JotCarPreviewUITests; productReference = {products["JotCarPreviewUITests"]}; productType = "com.apple.product-type.bundle.ui-testing";')
projconfig=configs('project','CLANG_ENABLE_MODULES = YES;')
proj=obj('project',f'isa = PBXProject; attributes = {{ LastUpgradeCheck = 2720; }}; buildConfigurationList = {projconfig}; compatibilityVersion = "Xcode 14.0"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en, Base); mainGroup = {mainGroup}; productRefGroup = {productGroup}; projectDirPath = ""; projectRoot = ""; targets = ({app}, {widget}, {test});')
(project/'project.pbxproj').write_text('// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n'+'\n'.join(objects)+f'\n}}; rootObject = {proj}; }}\n')
plistlib.dump({'CFBundleURLTypes':[{'CFBundleURLName':'local.jot.carpreview','CFBundleURLSchemes':['jotcarpreview']}], 'UIApplicationSceneManifest':{'UIApplicationSupportsMultipleScenes':True,'UISceneConfigurations':{'CPTemplateApplicationSceneSessionRoleApplication':[{'UISceneConfigurationName':'JotCarPlay','UISceneClassName':'CPTemplateApplicationScene','UISceneDelegateClassName':'$(PRODUCT_MODULE_NAME).JotCarPlaySceneDelegate'}]}},'UISupportedInterfaceOrientations':['UIInterfaceOrientationLandscapeLeft','UIInterfaceOrientationLandscapeRight']},(root/'Sources/Info.plist').open('wb'))
plistlib.dump({'NSExtension':{'NSExtensionPointIdentifier':'com.apple.widgetkit-extension'}},(root/'Widget/Info.plist').open('wb'))
schemes=project/'xcshareddata/xcschemes';schemes.mkdir(parents=True,exist_ok=True)
def ref(target,name,extension): return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="{name}.{extension}" BlueprintName="{name}" ReferencedContainer="container:JotCarPreview.xcodeproj"/>'
(schemes/'JotCarPreview.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2720" version="1.3"><BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{ref(app,'JotCarPreview','app')}</BuildActionEntry></BuildActionEntries></BuildAction><TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO">{ref(test,'JotCarPreviewUITests','xctest')}</TestableReference></Testables></TestAction><LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{ref(app,'JotCarPreview','app')}</BuildableProductRunnable></LaunchAction><ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{ref(app,'JotCarPreview','app')}</BuildableProductRunnable></ProfileAction><AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/></Scheme>''')
print(project)

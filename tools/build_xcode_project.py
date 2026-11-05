#!/usr/bin/env python3
"""Produce a self-contained Xcode project without requiring XcodeGen on this host.
The maintained generator for future development is `project.yml` (XcodeGen)."""
from pathlib import Path
import hashlib
from xml.sax.saxutils import escape

root=Path(__file__).resolve().parent.parent
proj=root/'InterviewSpeakingCoach.xcodeproj'
(proj/'xcshareddata/xcschemes').mkdir(parents=True,exist_ok=True)

def oid(label):return hashlib.sha1(('InterviewSpeakingCoachNative::'+label).encode()).hexdigest()[:24].upper()

def r(label):return oid(label)+' /* '+label.split('/')[-1]+' */'

objects={}
def add(name,content):
    objects[name]=content
    return oid(name)

def arr(seq):
    return '(\n' + ''.join('                '+r(x)+',\n' for x in seq) + '            )'

source_dirs=['App','Models','Services','ViewModels','Views']
sources=[p.relative_to(root).as_posix() for d in source_dirs for p in sorted((root/d).glob('*.swift'))]
tests=[p.relative_to(root).as_posix() for p in sorted((root/'Tests').glob('*.swift'))]
for f in sources+tests:
    name=Path(f).name
    add('File/'+f,'{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = '+name+'; sourceTree = "<group>"; }')
for f in ['Support/iOS-Info.plist','Support/macOS-Info.plist','Support/macOS.entitlements']:
    name=Path(f).name
    type_='text.plist.xml'
    add('File/'+f,'{isa = PBXFileReference; lastKnownFileType = '+type_+'; path = '+name+'; sourceTree = "<group>"; }')
for target,product,kind in [('Mac','InterviewSpeakingCoach.app','wrapper.application'),('iOS','InterviewSpeakingCoach.app','wrapper.application'),('MacTests','InterviewSpeakingCoachTests.xctest','wrapper.cfbundle'),('iOSTests','InterviewSpeakingCoachTests.xctest','wrapper.cfbundle')]:
    add('Product/'+target,'{isa = PBXFileReference; explicitFileType = '+kind+'; includeInIndex = 0; path = '+product+'; sourceTree = BUILT_PRODUCTS_DIR; }')

for f in sources:
    for target in ('Mac','iOS'):
        add('Build/'+target+'/'+f,'{isa = PBXBuildFile; fileRef = '+r('File/'+f)+'; }')
for f in tests:
    for target in ('MacTests','iOSTests'):
        add('Build/'+target+'/'+f,'{isa = PBXBuildFile; fileRef = '+r('File/'+f)+'; }')

for d in source_dirs+['Tests','Support']:
    files=(sources if d != 'Tests' else tests)
    if d == 'Support': files=['Support/iOS-Info.plist','Support/macOS-Info.plist','Support/macOS.entitlements']
    else: files=[f for f in files if f.startswith(d+'/')]
    add('Group/'+d,'{isa = PBXGroup; children = '+arr(['File/'+f for f in files])+'; path = '+d+'; sourceTree = "<group>"; }')
add('Group/Products','{isa = PBXGroup; children = '+arr(['Product/'+t for t in ('Mac','iOS','MacTests','iOSTests')])+'; name = Products; sourceTree = "<group>"; }')
add('Group/Root','{isa = PBXGroup; children = '+arr(['Group/'+d for d in source_dirs+['Tests','Support','Products']])+'; sourceTree = "<group>"; }')

target_names={'Mac':'InterviewSpeakingCoach-macOS','iOS':'InterviewSpeakingCoach-iOS','MacTests':'InterviewSpeakingCoachTests-macOS','iOSTests':'InterviewSpeakingCoachTests-iOS'}

for t in target_names:
    build_files=['Build/'+t+'/'+f for f in (sources if t in ('Mac','iOS') else tests)]
    add('Sources/'+t,'{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = '+arr(build_files)+'; runOnlyForDeploymentPostprocessing = 0; }')
    add('Frameworks/'+t,'{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }')
    add('Resources/'+t,'{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }')

for t in ('MacTests','iOSTests'):
    app='Mac' if t=='MacTests' else 'iOS'
    add('Proxy/'+t,'{isa = PBXContainerItemProxy; containerPortal = '+r('Project')+'; proxyType = 1; remoteGlobalIDString = '+oid('Target/'+app)+'; remoteInfo = "'+target_names[app]+'"; }')
    add('Dependency/'+t,'{isa = PBXTargetDependency; target = '+r('Target/'+app)+'; targetProxy = '+r('Proxy/'+t)+'; }')

for t in target_names:
    settings=['Config/'+t+'/Debug','Config/'+t+'/Release']
    add('ConfigList/'+t,'{isa = XCConfigurationList; buildConfigurations = '+arr(settings)+'; defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug; }')
    is_app=t in ('Mac','iOS')
    pname='InterviewSpeakingCoach' if is_app else 'InterviewSpeakingCoachTests'
    product_type='com.apple.product-type.application' if is_app else 'com.apple.product-type.bundle.unit-test'
    deps=arr(['Dependency/'+t]) if not is_app else '()'
    content='''{isa = PBXNativeTarget;
    buildConfigurationList = %s;
    buildPhases = %s;
    buildRules = ();
    dependencies = %s;
    name = "%s";
    productName = %s;
    productReference = %s;
    productType = "%s";
    }'''%(r('ConfigList/'+t), arr(['Sources/'+t,'Frameworks/'+t,'Resources/'+t]),deps,target_names[t],pname,r('Product/'+t),product_type)
    add('Target/'+t,content)

def quote(val):
    if isinstance(val,int): return str(val)
    if val in ('YES','NO'): return val
    return '"'+str(val).replace('\\','\\\\').replace('"','\\"')+'"'

def buildconfig(settings): return '{isa = XCBuildConfiguration; buildSettings = {\n'+''.join('            '+k+' = '+quote(v)+';\n' for k,v in settings.items())+'        }; name = '+settings.pop('_CONFIG_NAME')+'; }'

for t in target_names:
    is_mac=t in ('Mac','MacTests')
    is_test=t in ('MacTests','iOSTests')
    for config in ('Debug','Release'):
        b={
            'SDKROOT':'macosx' if is_mac else 'iphoneos',
            'SWIFT_VERSION':'5.0',
            'PRODUCT_NAME':'InterviewSpeakingCoachTests' if is_test else 'InterviewSpeakingCoach',
            'PRODUCT_MODULE_NAME':'InterviewSpeakingCoachTests' if is_test else 'InterviewSpeakingCoach',
            'PRODUCT_BUNDLE_IDENTIFIER':('net.icuai.interviewspeakingcoach.'+('macos' if is_mac else 'ios')+('.tests' if is_test else '')),
            'CODE_SIGN_STYLE':'Automatic',
            'MARKETING_VERSION':'0.2.0',
            'CURRENT_PROJECT_VERSION':'1',
            'SWIFT_OPTIMIZATION_LEVEL':'-Onone' if config=='Debug' else '-O',
            'MACOSX_DEPLOYMENT_TARGET':'15.0' if is_mac else '',
            'IPHONEOS_DEPLOYMENT_TARGET':'18.0' if not is_mac else '',
            'GENERATE_INFOPLIST_FILE':'YES' if is_test else 'NO',
        }
        b={k:v for k,v in b.items() if v != ''}
        if not is_test:
            b['INFOPLIST_FILE']='Support/macOS-Info.plist' if is_mac else 'Support/iOS-Info.plist'
            b['SWIFT_EMIT_LOC_STRINGS']='YES'
        if is_mac and not is_test:
            b['CODE_SIGN_ENTITLEMENTS']='Support/macOS.entitlements'
            b['ENABLE_APP_SANDBOX']='YES'
        if not is_mac and not is_test:
            b['TARGETED_DEVICE_FAMILY']='1,2'
        if is_test:
            b['TEST_TARGET_NAME']=target_names['Mac' if is_mac else 'iOS']
            b['TEST_HOST']='$(BUILT_PRODUCTS_DIR)/InterviewSpeakingCoach.app/'+('Contents/MacOS/' if is_mac else '')+'InterviewSpeakingCoach'
            b['BUNDLE_LOADER']='$(TEST_HOST)'
        st='{isa = XCBuildConfiguration; buildSettings = {\n'+''.join('            '+k+' = '+quote(v)+';\n' for k,v in b.items())+'        }; name = '+config+'; }'
        add('Config/'+t+'/'+config,st)

for c in ('Debug','Release'):
    b={'ALWAYS_SEARCH_USER_PATHS':'NO','CLANG_ENABLE_MODULES':'YES',
       'SWIFT_VERSION':'5.0','SWIFT_STRICT_CONCURRENCY':'minimal',
       'ENABLE_TESTABILITY':'YES' if c=='Debug' else 'NO',
       'DEBUG_INFORMATION_FORMAT':'dwarf' if c=='Debug' else 'dwarf-with-dsym',
       'GCC_OPTIMIZATION_LEVEL':'0' if c=='Debug' else 's',
       'SWIFT_ACTIVE_COMPILATION_CONDITIONS':'DEBUG' if c=='Debug' else ''}
    b={k:v for k,v in b.items() if v}
    st='{isa = XCBuildConfiguration; buildSettings = {\n'+''.join('            '+k+' = '+quote(v)+';\n' for k,v in b.items())+'        }; name = '+c+'; }'
    add('Config/Project/'+c,st)
add('ConfigList/Project','{isa = XCConfigurationList; buildConfigurations = '+arr(['Config/Project/Debug','Config/Project/Release'])+'; defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug; }')

add('Project','''{isa = PBXProject;
    attributes = {
        BuildIndependentTargetsInParallel = YES;
        LastUpgradeCheck = 1600;
        TargetAttributes = {
'''+''.join('            '+oid('Target/'+t)+' = { CreatedOnToolsVersion = 16.0; };\n' for t in target_names)+'''        };
    };
    buildConfigurationList = '''+r('ConfigList/Project')+''';
    compatibilityVersion = "Xcode 14.0";
    developmentRegion = en;
    hasScannedForEncodings = 0;
    knownRegions = (en, Base);
    mainGroup = '''+r('Group/Root')+''';
    productRefGroup = '''+r('Group/Products')+''';
    projectDirPath = "";
    projectRoot = "";
    targets = '''+arr(['Target/'+t for t in target_names])+''';
    }''')

lines=['// !$*UTF8*$!','{','    archiveVersion = 1;','    classes = {};', '    objectVersion = 56;','    objects = {']
for name,contents in sorted(objects.items()):
    lines.append('        '+oid(name)+' /* '+name+' */ = '+contents+';')
lines.extend(['    };','    rootObject = '+r('Project')+';','}'])
(proj/'project.pbxproj').write_text('\n'.join(lines)+'\n')

for platform,tid,tests in [('macOS','Mac','MacTests'),('iOS','iOS','iOSTests')]:
    scheme=target_names[tid]
    appid=oid('Target/'+tid)
    testid=oid('Target/'+tests)
    build=f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{appid}" BuildableName="InterviewSpeakingCoach.app" BlueprintName="{scheme}" ReferencedContainer="container:InterviewSpeakingCoach.xcodeproj"/>'
    testref=f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{testid}" BuildableName="InterviewSpeakingCoachTests.xctest" BlueprintName="{target_names[tests]}" ReferencedContainer="container:InterviewSpeakingCoach.xcodeproj"/>'
    xml=f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
<BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{build}</BuildActionEntry>
</BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.PosixSpawn" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO">{testref}</TestableReference></Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.PosixSpawn" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{build}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{build}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
'''
    (proj/'xcshareddata/xcschemes'/f'{scheme}.xcscheme').write_text(xml)
print('Generated',proj)
print('Source files',len(sources),'Tests',len(tests),'Objects',len(objects))

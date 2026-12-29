"""Lager Abo.xcodeproj: appen, enhetstester og skjermtester. Kjøres bare når prosjektet endres."""
import os
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "skall/Abo.xcodeproj"); i = lambda n: f"AB{n:022d}"
T = [("Abo", 10, "application", "app"), ("AboTester", 20, "bundle.unit-test", "xctest"), ("AboUITester", 30, "bundle.ui-testing", "xctest")]
o = []
for n, b, typ, e in T:
    o.append(f'{i(b)} = {{isa = PBXFileReference; explicitFileType = "wrapper.{"application" if e == "app" else "cfbundle"}"; includeInIndex = 0; path = {n}.{e}; sourceTree = BUILT_PRODUCTS_DIR; }};')
    o.append(f'{i(b+1)} = {{isa = PBXFileSystemSynchronizedRootGroup; path = {n}; sourceTree = "<group>"; }};')
    for k, t in ((2, "Sources"), (3, "Frameworks"), (4, "Resources")): o.append(f'{i(b+k)} = {{isa = PBX{t}BuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};')
    dep = "" if n == "Abo" else i(b + 6)
    if dep:
        o.append(f'{i(b+7)} = {{isa = PBXContainerItemProxy; containerPortal = {i(1)}; proxyType = 1; remoteGlobalIDString = {i(15)}; remoteInfo = Abo; }};'); o.append(f'{dep} = {{isa = PBXTargetDependency; target = {i(15)}; targetProxy = {i(b+7)}; }};')
    o.append(f'{i(b+5)} = {{isa = PBXNativeTarget; buildConfigurationList = {i(b+8)}; buildPhases = ({i(b+2)}, {i(b+3)}, {i(b+4)}); buildRules = (); dependencies = ({dep}); fileSystemSynchronizedGroups = ({i(b+1)}); name = {n}; productName = {n}; productReference = {i(b)}; productType = "com.apple.product-type.{typ}"; }};')
    s = {"PRODUCT_NAME": '"$(TARGET_NAME)"', "PRODUCT_BUNDLE_IDENTIFIER": f"no.sparhell.prove.{n.lower()}", "SWIFT_VERSION": "5.0", "GENERATE_INFOPLIST_FILE": "YES", "TARGETED_DEVICE_FAMILY": "1", "CODE_SIGN_STYLE": "Manual", "CODE_SIGN_IDENTITY": '"-"', "CURRENT_PROJECT_VERSION": "1", "MARKETING_VERSION": "0.1"}
    if n == "Abo": s |= {"INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES", "INFOPLIST_KEY_UILaunchScreen_Generation": "YES", "INFOPLIST_KEY_CFBundleDevelopmentRegion": "nb"}
    if n == "AboTester": s |= {"TEST_HOST": '"$(BUILT_PRODUCTS_DIR)/Abo.app/Abo"', "BUNDLE_LOADER": '"$(TEST_HOST)"'}
    if n == "AboUITester": s |= {"TEST_TARGET_NAME": "Abo"}
    o.append(f'{i(b+9)} = {{isa = XCBuildConfiguration; buildSettings = {{ {" ".join(f"{k} = {v};" for k, v in s.items())} }}; name = Debug; }};')
    o.append(f'{i(b+8)} = {{isa = XCConfigurationList; buildConfigurations = ({i(b+9)}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug; }};')
o.append(f'{i(3)} = {{isa = PBXGroup; children = ({", ".join(i(b) for _, b, *_ in T)}); name = Products; sourceTree = "<group>"; }};')
o.append(f'{i(2)} = {{isa = PBXGroup; children = ({", ".join(i(b+1) for _, b, *_ in T)}, {i(3)}); sourceTree = "<group>"; }};')
o.append(f'{i(5)} = {{isa = XCBuildConfiguration; buildSettings = {{ SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = 26.0; ENABLE_TESTABILITY = YES; ONLY_ACTIVE_ARCH = YES; SWIFT_OPTIMIZATION_LEVEL = "-Onone"; GCC_OPTIMIZATION_LEVEL = 0; DEBUG_INFORMATION_FORMAT = dwarf; SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG; ENABLE_USER_SCRIPT_SANDBOXING = YES; CLANG_ENABLE_MODULES = YES; }}; name = Debug; }};')
o.append(f'{i(4)} = {{isa = XCConfigurationList; buildConfigurations = ({i(5)}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug; }};')
o.append(f'{i(1)} = {{isa = PBXProject; attributes = {{ BuildIndependentTargetsInParallel = 1; LastUpgradeCheck = 1600; TargetAttributes = {{ {i(25)} = {{TestTargetID = {i(15)}; }}; {i(35)} = {{TestTargetID = {i(15)}; }}; }}; }}; buildConfigurationList = {i(4)}; developmentRegion = nb; hasScannedForEncodings = 0; knownRegions = (nb, Base); mainGroup = {i(2)}; minimizedProjectReferenceProxies = 1; preferredProjectObjectVersion = 77; productRefGroup = {i(3)}; projectDirPath = ""; projectRoot = ""; targets = ({", ".join(i(b+5) for _, b, *_ in T)}); }};')
open(f"{R}/project.pbxproj", "w").write("// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {\n\t};\n\tobjectVersion = 77;\n\tobjects = {\n\t\t" + "\n\t\t".join(o) + f"\n\t}};\n\trootObject = {i(1)};\n}}\n")
ref = lambda n, b, e: f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{i(b+5)}" BuildableName="{n}.{e}" BlueprintName="{n}" ReferencedContainer="container:Abo.xcodeproj"></BuildableReference>'
open(f"{R}/xcshareddata/xcschemes/Abo.xcscheme", "w").write(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.7">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{ref("Abo", 10, "app")}</BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.PosixSpawn" shouldUseLaunchSchemeArgsEnv="YES"><Testables>{"".join(f'<TestableReference skipped="NO" parallelizable="NO">{ref(n, b, e)}</TestableReference>' for n, b, _, e in T[1:])}</Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.PosixSpawn" launchStyle="0"><BuildableProductRunnable runnableDebuggingMode="0">{ref("Abo", 10, "app")}</BuildableProductRunnable></LaunchAction>
</Scheme>
''')

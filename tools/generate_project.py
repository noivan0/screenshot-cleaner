#!/usr/bin/env python3
"""Generate ScreenshotCleaner.xcodeproj/project.pbxproj and the shared scheme.

Deterministic 24-hex IDs (sha1 of a seed string) so regeneration is stable.
Run from anywhere: python3 generate_project.py
"""
import hashlib
from pathlib import Path

APP_DIR = Path(__file__).resolve().parent.parent
SRC = APP_DIR / "ScreenshotCleaner"
PROJ = APP_DIR / "ScreenshotCleaner.xcodeproj"

BUNDLE_ID = "com.kimdoosi.screenshotcleaner"
TARGET = "ScreenshotCleaner"
TEST_TARGET = "ScreenshotCleanerTests"
TEST_SOURCES = ["PureLogicTests.swift"]  # Tests/ 아래


def uid(seed: str) -> str:
    return hashlib.sha1(seed.encode()).hexdigest()[:24].upper()


# ---------------------------------------------------------------- files
SOURCES = [
    "ScreenshotCleanerApp.swift",
    "DemoSeed.swift",
    "Models/ScreenshotItem.swift",
    "Models/ScreenshotCategory.swift",
    "Services/PhotoLibraryService.swift",
    "Services/OCRService.swift",
    "Services/StoreService.swift",
    "Services/UsageLimits.swift",
    "Views/ContentView.swift",
    "Views/LibraryView.swift",
    "Views/ReviewView.swift",
    "Views/SearchView.swift",
    "Views/ScreenshotDetailView.swift",
    "Views/PaywallView.swift",
    "Views/SettingsView.swift",
    "Views/Components/ScreenshotCell.swift",
    "Views/Components/DesignSystem.swift",
    "Views/VaultView.swift",
    "Views/DuplicatesView.swift",
    "Services/VaultService.swift",
    "Services/DuplicateEngine.swift",
    "Core/PureLogic.swift",
]
RESOURCES = [
    "Resources/Assets.xcassets",
    "Resources/Localizable.xcstrings",
    "Resources/PrivacyInfo.xcprivacy",
]

FILE_TYPES = {
    ".swift": "sourcecode.swift",
    ".xcassets": "folder.assetcatalog",
    ".xcstrings": "text.xcstrings",
    ".xcprivacy": "text.plist.xml",
    ".strings": "text.plist.strings",
}


def file_type(path: str) -> str:
    for ext, t in FILE_TYPES.items():
        if path.endswith(ext):
            return t
    raise ValueError(path)


# ---------------------------------------------------------------- ids
ids = {}
def I(name: str) -> str:
    if name not in ids:
        ids[name] = uid(name)
    return ids[name]

# object ids
PBX_PROJECT = I("PBXProject")
MAIN_GROUP = I("group:main")
PRODUCTS_GROUP = I("group:Products")
APP_GROUP = I("group:ScreenshotCleaner")
MODELS_GROUP = I("group:Models")
SERVICES_GROUP = I("group:Services")
VIEWS_GROUP = I("group:Views")
COMPONENTS_GROUP = I("group:Views/Components")
RESOURCES_GROUP = I("group:Resources")
CORE_GROUP = I("group:Core")
VARIANT_STRINGS = I("variant:InfoPlist.strings")
TARGET_OBJ = I("target:ScreenshotCleaner")
PRODUCT_REF = I("fileref:ScreenshotCleaner.app")
SOURCES_PHASE = I("phase:Sources")
FRAMEWORKS_PHASE = I("phase:Frameworks")
RESOURCES_PHASE = I("phase:Resources")
PROJ_CONFIG_LIST = I("configlist:project")
TARGET_CONFIG_LIST = I("configlist:target")
PROJ_DEBUG = I("config:project:Debug")
PROJ_RELEASE = I("config:project:Release")
TARGET_DEBUG = I("config:target:Debug")
TARGET_RELEASE = I("config:target:Release")
TESTS_GROUP = I("group:Tests")
TEST_TARGET_OBJ = I("target:ScreenshotCleanerTests")
TEST_PRODUCT_REF = I("fileref:ScreenshotCleanerTests.xctest")
TEST_SOURCES_PHASE = I("phase:TestSources")
TEST_FRAMEWORKS_PHASE = I("phase:TestFrameworks")
TEST_RESOURCES_PHASE = I("phase:TestResources")
TEST_CONFIG_LIST = I("configlist:testtarget")
TEST_DEBUG = I("config:testtarget:Debug")
TEST_RELEASE = I("config:testtarget:Release")
TEST_DEPENDENCY = I("dependency:test->app")
TEST_PROXY = I("proxy:test->app")

build_files = {}
file_refs = {}
for rel in SOURCES + RESOURCES:
    file_refs[rel] = I(f"fileref:{rel}")
    build_files[rel] = I(f"buildfile:{rel}")
for locale in ("en", "ko", "ja"):
    rel = f"Resources/{locale}.lproj/InfoPlist.strings"
    file_refs[rel] = I(f"fileref:{rel}")
test_build_files = {}
test_file_refs = {}
for rel in TEST_SOURCES:
    test_file_refs[rel] = I(f"fileref:Tests/{rel}")
    test_build_files[rel] = I(f"buildfile:Tests/{rel}")

groups = {
    "main": MAIN_GROUP,
    "products": PRODUCTS_GROUP,
    "app": APP_GROUP,
    "models": MODELS_GROUP,
    "services": SERVICES_GROUP,
    "views": VIEWS_GROUP,
    "components": COMPONENTS_GROUP,
    "resources": RESOURCES_GROUP,
}


def q(s: str) -> str:
    """Quote a pbxproj string value when needed."""
    if s == "":
        return '""'
    if all(c.isalnum() or c in "_-./" for c in s):
        return s
    return '"%s"' % s.replace("\\", "\\\\").replace('"', '\\"')


def build_file_section() -> str:
    lines = []
    for rel in SOURCES + RESOURCES:
        lines.append(
            f"\t\t{build_files[rel]} /* {Path(rel).name} in {'Sources' if rel in SOURCES else 'Resources'} */ = {{isa = PBXBuildFile; fileRef = {file_refs[rel]} /* {Path(rel).name} */; }};"
        )
    for rel in TEST_SOURCES:
        lines.append(
            f"\t\t{test_build_files[rel]} /* {rel} in Sources */ = {{isa = PBXBuildFile; fileRef = {test_file_refs[rel]} /* {rel} */; }};"
        )
    # InfoPlist.strings: ONE build file referencing the variant group.
    lines.append(
        f"\t\t{I('buildfile:InfoPlist.strings')} /* InfoPlist.strings in Resources */ = {{isa = PBXBuildFile; fileRef = {VARIANT_STRINGS} /* InfoPlist.strings */; }};"
    )
    return "\n".join(lines)


def file_ref_section() -> str:
    lines = []
    for rel in SOURCES + RESOURCES:
        lines.append(
            f"\t\t{file_refs[rel]} /* {Path(rel).name} */ = {{isa = PBXFileReference; lastKnownFileType = {file_type(rel)}; path = {rel}; sourceTree = \"<group>\"; }};"
        )
    for locale in ("en", "ko", "ja"):
        rel = f"Resources/{locale}.lproj/InfoPlist.strings"
        lines.append(
            f"\t\t{file_refs[rel]} /* {locale} */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.strings; name = {locale}; path = {locale}.lproj/InfoPlist.strings; sourceTree = \"<group>\"; }};"
        )
    for rel in TEST_SOURCES:
        lines.append(
            f"\t\t{test_file_refs[rel]} /* {rel} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {rel}; sourceTree = \"<group>\"; }};"
        )
    lines.append(
        f"\t\t{TEST_PRODUCT_REF} /* ScreenshotCleanerTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = ScreenshotCleanerTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};"
    )
    lines.append(
        f"\t\t{PRODUCT_REF} /* ScreenshotCleaner.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = ScreenshotCleaner.app; sourceTree = BUILT_PRODUCTS_DIR; }};"
    )
    return "\n".join(lines)


def group_section() -> str:
    def group(gid, name, children, path=None):
        kids = ",\n".join(f"\t\t\t\t{c}" for c in children)
        path_line = f"path = {q(path)};\n\t\t\t" if path else ""
        return (
            f"\t\t{gid} /* {name} */ = {{isa = PBXGroup; children = (\n{kids},\n\t\t\t); "
            f"name = {q(name)}; {path_line}sourceTree = \"<group>\"; }};"
        )

    src_children = [file_refs["ScreenshotCleanerApp.swift"], file_refs["DemoSeed.swift"], MODELS_GROUP, SERVICES_GROUP, VIEWS_GROUP, CORE_GROUP, RESOURCES_GROUP]
    core = [file_refs[r] for r in SOURCES if r.startswith("Core/")]
    models = [file_refs[r] for r in SOURCES if r.startswith("Models/")]
    services = [file_refs[r] for r in SOURCES if r.startswith("Services/")]
    views = [file_refs[r] for r in SOURCES if r.startswith("Views/") and "/" not in r[len("Views/"):]] + [COMPONENTS_GROUP]
    components = [file_refs[r] for r in SOURCES if r.startswith("Views/Components/")]
    resources = [file_refs[r] for r in RESOURCES] + [VARIANT_STRINGS]

    parts = [
        group(MAIN_GROUP, "ScreenshotCleaner", [APP_GROUP, TESTS_GROUP, PRODUCTS_GROUP]),
        group(PRODUCTS_GROUP, "Products", [PRODUCT_REF, TEST_PRODUCT_REF]),
        group(TESTS_GROUP, "Tests", [test_file_refs[r] for r in TEST_SOURCES], path="Tests"),
        group(APP_GROUP, "ScreenshotCleaner", src_children, path="ScreenshotCleaner"),
        group(MODELS_GROUP, "Models", models),
        group(SERVICES_GROUP, "Services", services),
        group(VIEWS_GROUP, "Views", views),
        group(COMPONENTS_GROUP, "Components", components),
        group(CORE_GROUP, "Core", core),
        group(RESOURCES_GROUP, "Resources", resources),
        f"\t\t{VARIANT_STRINGS} /* InfoPlist.strings */ = {{isa = PBXVariantGroup; children = (\n\t\t\t\t{file_refs['Resources/en.lproj/InfoPlist.strings']},\n\t\t\t\t{file_refs['Resources/ko.lproj/InfoPlist.strings']},\n\t\t\t\t{file_refs['Resources/ja.lproj/InfoPlist.strings']},\n\t\t\t); name = InfoPlist.strings; path = Resources; sourceTree = \"<group>\"; }};",
    ]
    return "\n".join(parts)


def settings_block(settings: dict, indent="\t\t\t") -> str:
    items = []
    for k, v in settings.items():
        if isinstance(v, list):
            vals = ",\n".join(f"{indent}\t{q(x)}" for x in v)
            items.append(f"{indent}{k} = (\n{vals},\n{indent});")
        else:
            items.append(f"{indent}{k} = {q(v)};")
    return "\n".join(items)


def config_section() -> str:
    proj_common = {
        "ALWAYS_SEARCH_USER_PATHS": "NO",
        "ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS": "YES",
        "CLANG_ANALYZER_NONNULL": "YES",
        "CLANG_ANALYZER_NUMBER_OBJECT_CONVERSION": "YES_AGGRESSIVE",
        "CLANG_CXX_LANGUAGE_STANDARD": "gnu++20",
        "CLANG_ENABLE_MODULES": "YES",
        "CLANG_ENABLE_OBJC_ARC": "YES",
        "CLANG_ENABLE_OBJC_WEAK": "YES",
        "CLANG_WARN_BLOCK_CAPTURE_AUTORELEASING": "YES",
        "CLANG_WARN_BOOL_CONVERSION": "YES",
        "CLANG_WARN_COMMA": "YES",
        "CLANG_WARN_CONSTANT_CONVERSION": "YES",
        "CLANG_WARN_DEPRECATED_OBJC_IMPLEMENTATIONS": "YES",
        "CLANG_WARN_DIRECT_OBJC_ISA_USAGE": "YES_ERROR",
        "CLANG_WARN_DOCUMENTATION_COMMENTS": "YES",
        "CLANG_WARN_EMPTY_BODY": "YES",
        "CLANG_WARN_ENUM_CONVERSION": "YES",
        "CLANG_WARN_INFINITE_RECURSION": "YES",
        "CLANG_WARN_INT_CONVERSION": "YES",
        "CLANG_WARN_NON_LITERAL_NULL_CONVERSION": "YES",
        "CLANG_WARN_OBJC_IMPLICIT_RETAIN_SELF": "YES",
        "CLANG_WARN_OBJC_LITERAL_CONVERSION": "YES",
        "CLANG_WARN_OBJC_ROOT_CLASS": "YES_ERROR",
        "CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER": "YES",
        "CLANG_WARN_RANGE_LOOP_ANALYSIS": "YES",
        "CLANG_WARN_STRICT_PROTOTYPES": "YES",
        "CLANG_WARN_SUSPICIOUS_MOVE": "YES",
        "CLANG_WARN_UNGUARDED_AVAILABILITY": "YES_AGGRESSIVE",
        "CLANG_WARN_UNREACHABLE_CODE": "YES",
        "CLANG_WARN__DUPLICATE_METHOD_MATCH": "YES",
        "COPY_PHASE_STRIP": "NO",
        "ENABLE_STRICT_OBJC_MSGSEND": "YES",
        "GCC_C_LANGUAGE_STANDARD": "gnu17",
        "GCC_DYNAMIC_NO_PIC": "NO",
        "GCC_NO_COMMON_BLOCKS": "YES",
        "GCC_WARN_64_TO_32_BIT_CONVERSION": "YES",
        "GCC_WARN_ABOUT_RETURN_TYPE": "YES_ERROR",
        "GCC_WARN_UNDECLARED_SELECTOR": "YES",
        "GCC_WARN_UNINITIALIZED_AUTOS": "YES_AGGRESSIVE",
        "GCC_WARN_UNUSED_FUNCTION": "YES",
        "GCC_WARN_UNUSED_VARIABLE": "YES",
        "LOCALIZATION_PREFS": "",
        "MTL_FAST_MATH": "YES",
        "SDKROOT": "iphoneos",
    }
    proj_debug = dict(proj_common)
    proj_debug.update({
        "DEBUG_INFORMATION_FORMAT": "dwarf",
        "ENABLE_TESTABILITY": "YES",
        "GCC_OPTIMIZATION_LEVEL": "0",
        "GCC_PREPROCESSOR_DEFINITIONS": ["DEBUG=1", "$(inherited)"],
        "MTL_ENABLE_DEBUG_INFO": "INCLUDE_SOURCE",
        "ONLY_ACTIVE_ARCH": "YES",
        "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG",
        "SWIFT_OPTIMIZATION_LEVEL": "-Onone",
    })
    proj_release = dict(proj_common)
    proj_release.update({
        "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym",
        "MTL_ENABLE_DEBUG_INFO": "NO",
        "SWIFT_COMPILATION_MODE": "wholemodule",
        "SWIFT_OPTIMIZATION_LEVEL": "-O",
    })
    target_common = {
        "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
        "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
        "CODE_SIGN_STYLE": "Automatic",
        "CURRENT_PROJECT_VERSION": "1",
        "ENABLE_PREVIEWS": "YES",
        "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
        "GENERATE_INFOPLIST_FILE": "NO",
        "INFOPLIST_FILE": "ScreenshotCleaner/Resources/Info.plist",
        "IPHONEOS_DEPLOYMENT_TARGET": "17.0",
        "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
        "MARKETING_VERSION": "1.0",
        "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID,
        "PRODUCT_NAME": "$(TARGET_NAME)",
        "SWIFT_EMBED_LIBRARIES_WITH_INSTALL": "YES",
        "SWIFT_VERSION": "5.0",
        "TARGETED_DEVICE_FAMILY": "1",
    }
    target_debug = dict(target_common)
    target_debug.update({"DEBUG_INFORMATION_FORMAT": "dwarf"})
    target_release = dict(target_common)
    target_release.update({"DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym"})
    test_common = {
        "BUNDLE_LOADER": "$(TEST_HOST)",
        "CODE_SIGN_STYLE": "Automatic",
        "CURRENT_PROJECT_VERSION": "1",
        "GENERATE_INFOPLIST_FILE": "YES",
        "IPHONEOS_DEPLOYMENT_TARGET": "17.0",
        "LD_RUNPATH_SEARCH_PATHS": [
            "$(inherited)", "@executable_path/Frameworks",
            "@loader_path/Frameworks",
        ],
        "MARKETING_VERSION": "1.0",
        "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID + "Tests",
        "PRODUCT_NAME": "$(TARGET_NAME)",
        "SWIFT_VERSION": "5.0",
        "TARGETED_DEVICE_FAMILY": "1",
        "TEST_HOST": "$(BUILT_PRODUCTS_DIR)/ScreenshotCleaner.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/ScreenshotCleaner",
    }

    def cfg(cid, name, settings):
        return (
            f"\t\t{cid} /* {name} */ = {{isa = XCBuildConfiguration; buildSettings = {{\n"
            f"{settings_block(settings)}\n\t\t\t}}; name = {name}; }};"
        )

    return "\n".join([
        cfg(PROJ_DEBUG, "Debug", proj_debug),
        cfg(PROJ_RELEASE, "Release", proj_release),
        cfg(TARGET_DEBUG, "Debug", target_debug),
        cfg(TARGET_RELEASE, "Release", target_release),
        cfg(TEST_DEBUG, "Debug", test_common),
        cfg(TEST_RELEASE, "Release", test_common),
    ])


def generate_pbxproj() -> str:
    src_bf = ",\n".join(f"\t\t\t\t{build_files[r]} /* {Path(r).name} */" for r in SOURCES)
    test_src_bf = ",\n".join(
        f"\t\t\t\t{test_build_files[r]} /* {r} */" for r in TEST_SOURCES
    )
    res_bf = ",\n".join(
        [f"\t\t\t\t{build_files[r]} /* {Path(r).name} */" for r in RESOURCES]
        + [f"\t\t\t\t{I('buildfile:InfoPlist.strings')} /* InfoPlist.strings */"]
    )
    return f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 56;
	objects = {{

/* Begin PBXBuildFile section */
{build_file_section()}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
{file_ref_section()}
/* End PBXFileReference section */

/* Begin PBXContainerItemProxy section */
		{TEST_PROXY} /* PBXContainerItemProxy */ = {{
			isa = PBXContainerItemProxy;
			containerPortal = {PBX_PROJECT} /* Project object */;
			proxyType = 1;
			remoteGlobalIDString = {TARGET_OBJ};
			remoteInfo = {TARGET};
		}};
/* End PBXContainerItemProxy section */

/* Begin PBXFrameworksBuildPhase section */
		{FRAMEWORKS_PHASE} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{TEST_FRAMEWORKS_PHASE} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
{group_section()}
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{TARGET_OBJ} /* {TARGET} */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {TARGET_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "{TARGET}" */;
			buildPhases = (
				{SOURCES_PHASE} /* Sources */,
				{FRAMEWORKS_PHASE} /* Frameworks */,
				{RESOURCES_PHASE} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = {TARGET};
			productName = {TARGET};
			productReference = {PRODUCT_REF} /* {TARGET}.app */;
			productType = "com.apple.product-type.application";
		}};
		{TEST_TARGET_OBJ} /* {TEST_TARGET} */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {TEST_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "{TEST_TARGET}" */;
			buildPhases = (
				{TEST_SOURCES_PHASE} /* Sources */,
				{TEST_FRAMEWORKS_PHASE} /* Frameworks */,
				{TEST_RESOURCES_PHASE} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
				{TEST_DEPENDENCY} /* PBXTargetDependency */,
			);
			name = {TEST_TARGET};
			productName = {TEST_TARGET};
			productReference = {TEST_PRODUCT_REF} /* {TEST_TARGET}.xctest */;
			productType = "com.apple.product-type.bundle.unit-test";
		}};
/* End PBXNativeTarget section */

/* Begin PBXTargetDependency section */
		{TEST_DEPENDENCY} /* PBXTargetDependency */ = {{
			isa = PBXTargetDependency;
			target = {TARGET_OBJ} /* {TARGET} */;
			targetProxy = {TEST_PROXY} /* PBXContainerItemProxy */;
		}};
/* End PBXTargetDependency section */

/* Begin PBXProject section */
		{PBX_PROJECT} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastUpgradeCheck = 1600;
				TargetAttributes = {{
					{TARGET_OBJ} = {{
						CreatedOnToolsVersion = 16.0;
					}};
					{TEST_TARGET_OBJ} = {{
						CreatedOnToolsVersion = 16.0;
						TestTargetID = {TARGET_OBJ};
					}};
				}};
			}};
			buildConfigurationList = {PROJ_CONFIG_LIST} /* Build configuration list for PBXProject "ScreenshotCleaner" */;
			compatibilityVersion = "Xcode 16.0";
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				ko,
				ja,
			);
			mainGroup = {MAIN_GROUP};
			productRefGroup = {PRODUCTS_GROUP} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{TARGET_OBJ} /* {TARGET} */,
				{TEST_TARGET_OBJ} /* {TEST_TARGET} */,
			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{RESOURCES_PHASE} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{res_bf},
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{TEST_RESOURCES_PHASE} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{SOURCES_PHASE} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{src_bf},
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{TEST_SOURCES_PHASE} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{test_src_bf},
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
{config_section()}
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{PROJ_CONFIG_LIST} /* Build configuration list for PBXProject "ScreenshotCleaner" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{PROJ_DEBUG} /* Debug */,
				{PROJ_RELEASE} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{TARGET_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "{TARGET}" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{TARGET_DEBUG} /* Debug */,
				{TARGET_RELEASE} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{TEST_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "{TEST_TARGET}" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{TEST_DEBUG} /* Debug */,
				{TEST_RELEASE} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
/* End XCConfigurationList section */
	}};
	rootObject = {PBX_PROJECT} /* Project object */;
}}
"""


def generate_scheme() -> str:
    ref = (
        f'<BuildableReference\n'
        f'               BuildableIdentifier = "primary"\n'
        f'               BlueprintIdentifier = "{TARGET_OBJ}"\n'
        f'               BuildableName = "ScreenshotCleaner.app"\n'
        f'               BlueprintName = "ScreenshotCleaner"\n'
        f'               ReferencedContainer = "container:ScreenshotCleaner.xcodeproj">\n'
        f'            </BuildableReference>'
    )
    test_ref = (
        f'<BuildableReference\n'
        f'               BuildableIdentifier = "primary"\n'
        f'               BlueprintIdentifier = "{TEST_TARGET_OBJ}"\n'
        f'               BuildableName = "ScreenshotCleanerTests.xctest"\n'
        f'               BlueprintName = "ScreenshotCleanerTests"\n'
        f'               ReferencedContainer = "container:ScreenshotCleaner.xcodeproj">\n'
        f'            </BuildableReference>'
    )
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES"
      buildArchitectures = "Automatic">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            {ref}
         </BuildActionEntry>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "NO"
            buildForProfiling = "NO"
            buildForArchiving = "NO"
            buildForAnalyzing = "YES">
            {test_ref}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference
            skipped = "NO"
            parallelizable = "YES">
            {test_ref}
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         {ref}
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         {ref}
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""


def main():
    PROJ.mkdir(parents=True, exist_ok=True)
    (PROJ / "project.pbxproj").write_text(generate_pbxproj(), encoding="utf-8")
    scheme_dir = PROJ / "xcshareddata" / "xcschemes"
    scheme_dir.mkdir(parents=True, exist_ok=True)
    (scheme_dir / "ScreenshotCleaner.xcscheme").write_text(generate_scheme(), encoding="utf-8")
    print(f"pbxproj objects: {len(ids)} unique ids")
    print(f"target id: {TARGET_OBJ}")


if __name__ == "__main__":
    main()

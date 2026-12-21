#!/usr/bin/env node
// 生成 MayQuery.xcodeproj/project.pbxproj（objectVersion 56，兼容 Xcode 14+）。
// 新增 Swift 文件或资源后执行：node scripts/gen_xcodeproj.js
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const SRC_DIR = path.join(ROOT, 'MayQuery');
const PBXPROJ = path.join(ROOT, 'MayQuery.xcodeproj', 'project.pbxproj');

let counter = 1;
function newId() {
  const hex = (0x4d4159510000000000000000n + BigInt(counter++)).toString(16).toUpperCase();
  return hex.padStart(24, '0');
}

const ids = {
  product: newId(),
  mainGroup: newId(),
  productsGroup: newId(),
  configGroup: newId(),
  infoPlistRef: newId(),
  mayGroup: newId(),
  target: newId(),
  project: newId(),
  sourcesPhase: newId(),
  frameworksPhase: newId(),
  resourcesPhase: newId(),
  projectConfigList: newId(),
  targetConfigList: newId(),
  projectDebug: newId(),
  projectRelease: newId(),
  targetDebug: newId(),
  targetRelease: newId(),
};

const buildFiles = [];
const fileRefs = [];
const groups = [];
const sourceBuildIds = [];
const resourceBuildIds = [];
const registeredIds = new Set(Object.values(ids));

function registerId(id) {
  if (registeredIds.has(id)) throw new Error('duplicate id ' + id);
  registeredIds.add(id);
  return id;
}

function quote(value) {
  if (/^[A-Za-z0-9_./]+$/.test(value)) return value;
  return '"' + value.replace(/\\/g, '\\\\').replace(/"/g, '\\"') + '"';
}

function addFileRef(filePath, fileType) {
  const id = registerId(newId());
  const name = path.basename(filePath);
  fileRefs.push(`\t\t${id} /* ${name} */ = {isa = PBXFileReference; lastKnownFileType = ${fileType}; path = ${quote(name)}; sourceTree = "<group>"; };`);
  return id;
}

function addBuildFile(fileRefId, fileName, phaseName) {
  const id = registerId(newId());
  buildFiles.push(`\t\t${id} /* ${fileName} in ${phaseName} */ = {isa = PBXBuildFile; fileRef = ${fileRefId} /* ${fileName} */; };`);
  return id;
}

function classify(name) {
  if (name.endsWith('.swift')) return 'sourcecode.swift';
  if (name.endsWith('.c')) return 'sourcecode.c.c';
  if (name.endsWith('.h')) return 'sourcecode.c.h';
  if (name.endsWith('.storyboard')) return 'file.storyboard';
  if (name.endsWith('.xib')) return 'file.xib';
  if (name.endsWith('.png')) return 'image.png';
  if (name.endsWith('.json')) return 'text.json';
  return 'text';
}

function isResource(name) {
  return name.endsWith('.xcassets') || name.endsWith('.storyboard') || name.endsWith('.xib') || name.endsWith('.png') || name.endsWith('.json');
}

// 递归收集目录：返回 { fileRefs: [ids], childGroupIds: [ids] }
function collectDirectory(dirPath, groupPathLabel) {
  const entries = fs.readdirSync(dirPath, { withFileTypes: true })
    .filter((e) => !e.name.startsWith('.') && e.name !== 'Contents.json')
    .sort((a, b) => {
      const aDir = a.isDirectory() && !a.name.endsWith('.xcassets');
      const bDir = b.isDirectory() && !b.name.endsWith('.xcassets');
      if (aDir !== bDir) return aDir ? -1 : 1;
      return a.name.localeCompare(b.name);
    });

  const children = [];
  const subgroupIds = [];
  const fileIds = [];

  for (const entry of entries) {
    const fullPath = path.join(dirPath, entry.name);
    const isAssetCatalog = entry.isDirectory() && entry.name.endsWith('.xcassets');
    if (entry.isDirectory() && !isAssetCatalog) {
      const result = collectDirectory(fullPath, groupPathLabel ? `${groupPathLabel}/${entry.name}` : entry.name);
      children.push(`${result.groupId} /* ${entry.name} */`);
      subgroupIds.push(result.groupId);
    } else {
      const fileType = isAssetCatalog ? 'folder.assetcatalog' : classify(entry.name);
      const refId = addFileRef(fullPath, fileType);
      fileIds.push(refId);
      children.push(`${refId} /* ${entry.name} */`);
      if (entry.name.endsWith('.swift') || entry.name.endsWith('.c')) {
        const buildId = addBuildFile(refId, entry.name, 'Sources');
        sourceBuildIds.push(buildId);
      } else if (isResource(entry.name)) {
        const buildId = addBuildFile(refId, entry.name, 'Resources');
        resourceBuildIds.push(buildId);
      }
    }
  }

  const groupId = registerId(newId());
  const groupName = path.basename(dirPath);
  groups.push([
    `\t\t${groupId} /* ${groupName} */ = {`,
    `\t\t\tisa = PBXGroup;`,
    `\t\t\tchildren = (`,
    ...children.map((c) => `\t\t\t\t${c},`),
    `\t\t\t);`,
    `\t\t\tpath = ${quote(groupName)};`,
    `\t\t\tsourceTree = "<group>";`,
    `\t\t};`,
  ].join('\n'));

  return { groupId, fileIds, subgroupIds };
}

// 1) MayQuery 源码组
const mayResult = collectDirectory(SRC_DIR, '');

// 2) Config 组（Info.plist 仅引用，不加入 Resources）
ids.infoPlistRef = addFileRef(path.join(ROOT, 'Config', 'Info.plist'), 'text.plist.xml');
groups.push([
  `\t\t${ids.configGroup} /* Config */ = {`,
  `\t\t\tisa = PBXGroup;`,
  `\t\t\tchildren = (`,
  `\t\t\t\t${ids.infoPlistRef} /* Info.plist */,`,
  `\t\t\t);`,
  `\t\t\tpath = Config;`,
  `\t\t\tsourceTree = "<group>";`,
  `\t\t};`,
].join('\n'));

// 3) Products 组
groups.push([
  `\t\t${ids.productsGroup} /* Products */ = {`,
  `\t\t\tisa = PBXGroup;`,
  `\t\t\tchildren = (`,
  `\t\t\t\t${ids.product} /* MayQuery.app */,`,
  `\t\t\t);`,
  `\t\t\tname = Products;`,
  `\t\t\tsourceTree = "<group>";`,
  `\t\t};`,
].join('\n'));

// 4) Main 组
groups.push([
  `\t\t${ids.mainGroup} = {`,
  `\t\t\tisa = PBXGroup;`,
  `\t\t\tchildren = (`,
  `\t\t\t\t${mayResult.groupId} /* MayQuery */,`,
  `\t\t\t\t${ids.configGroup} /* Config */,`,
  `\t\t\t\t${ids.productsGroup} /* Products */,`,
  `\t\t\t);`,
  `\t\t\tsourceTree = "<group>";`,
  `\t\t};`,
].join('\n'));

// Products 文件引用
fileRefs.push(`\t\t${ids.product} /* MayQuery.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = MayQuery.app; sourceTree = BUILT_PRODUCTS_DIR; };`);

const projectDebugSettings = {
  ALWAYS_SEARCH_USER_PATHS: 'NO',
  ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS: 'YES',
  CLANG_ANALYZER_NONNULL: 'YES',
  CLANG_CXX_LANGUAGE_STANDARD: '"gnu++20"',
  CLANG_ENABLE_MODULES: 'YES',
  CLANG_ENABLE_OBJC_ARC: 'YES',
  CLANG_ENABLE_OBJC_WEAK: 'YES',
  COPY_PHASE_STRIP: 'NO',
  DEBUG_INFORMATION_FORMAT: 'dwarf',
  ENABLE_STRICT_OBJC_MSGSEND: 'YES',
  ENABLE_TESTABILITY: 'YES',
  ENABLE_USER_SCRIPT_SANDBOXING: 'YES',
  GCC_C_LANGUAGE_STANDARD: 'gnu17',
  GCC_DYNAMIC_NO_PIC: 'NO',
  GCC_NO_COMMON_BLOCKS: 'YES',
  GCC_OPTIMIZATION_LEVEL: '0',
  GCC_PREPROCESSOR_DEFINITIONS: '(\n\t\t\t\t\t"DEBUG=1",\n\t\t\t\t\t"$(inherited)",\n\t\t\t\t)',
  IPHONEOS_DEPLOYMENT_TARGET: '16.0',
  LOCALIZATION_PREFERS_STRING_CATALOGS: 'YES',
  MTL_ENABLE_DEBUG_INFO: 'INCLUDE_SOURCE',
  MTL_FAST_MATH: 'YES',
  ONLY_ACTIVE_ARCH: 'YES',
  SDKROOT: 'iphoneos',
  SWIFT_ACTIVE_COMPILATION_CONDITIONS: '"DEBUG $(inherited)"',
  SWIFT_OPTIMIZATION_LEVEL: '"-Onone"',
  SWIFT_STRICT_CONCURRENCY: 'minimal',
  SWIFT_VERSION: '5.0',
};

const projectReleaseSettings = {
  ALWAYS_SEARCH_USER_PATHS: 'NO',
  ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS: 'YES',
  CLANG_ANALYZER_NONNULL: 'YES',
  CLANG_CXX_LANGUAGE_STANDARD: '"gnu++20"',
  CLANG_ENABLE_MODULES: 'YES',
  CLANG_ENABLE_OBJC_ARC: 'YES',
  CLANG_ENABLE_OBJC_WEAK: 'YES',
  COPY_PHASE_STRIP: 'NO',
  DEBUG_INFORMATION_FORMAT: '"dwarf-with-dsym"',
  ENABLE_NS_ASSERTIONS: 'NO',
  ENABLE_STRICT_OBJC_MSGSEND: 'YES',
  ENABLE_USER_SCRIPT_SANDBOXING: 'YES',
  GCC_C_LANGUAGE_STANDARD: 'gnu17',
  GCC_NO_COMMON_BLOCKS: 'YES',
  IPHONEOS_DEPLOYMENT_TARGET: '16.0',
  LOCALIZATION_PREFERS_STRING_CATALOGS: 'YES',
  MTL_ENABLE_DEBUG_INFO: 'NO',
  MTL_FAST_MATH: 'YES',
  SDKROOT: 'iphoneos',
  SWIFT_COMPILATION_MODE: 'wholemodule',
  SWIFT_STRICT_CONCURRENCY: 'minimal',
  SWIFT_VERSION: '5.0',
  VALIDATE_PRODUCT: 'YES',
};

const targetCommonSettings = {
  ASSETCATALOG_COMPILER_APPICON_NAME: 'AppIcon',
  ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME: 'AccentColor',
  CODE_SIGN_STYLE: 'Automatic',
  CURRENT_PROJECT_VERSION: '1',
  DEVELOPMENT_TEAM: '""',
  ENABLE_PREVIEWS: 'YES',
  GENERATE_INFOPLIST_FILE: 'NO',
  INFOPLIST_FILE: 'Config/Info.plist',
  IPHONEOS_DEPLOYMENT_TARGET: '16.0',
  LD_RUNPATH_SEARCH_PATHS: '(\n\t\t\t\t\t"$(inherited)",\n\t\t\t\t\t"@executable_path/Frameworks",\n\t\t\t\t)',
  MARKETING_VERSION: '1.0.0',
  MAY_DEFAULT_TOKEN: '""',
  PRODUCT_BUNDLE_IDENTIFIER: 'com.may.studentquery',
  PRODUCT_NAME: '"$(TARGET_NAME)"',
  SWIFT_EMIT_LOC_STRINGS: 'YES',
  SWIFT_OBJC_BRIDGING_HEADER: '"MayQuery/MayQuery-Bridging-Header.h"',
  SWIFT_STRICT_CONCURRENCY: 'minimal',
  SWIFT_VERSION: '5.0',
  TARGETED_DEVICE_FAMILY: '"1,2"',
};

function renderSettings(settings, indent) {
  return Object.keys(settings).map((key) => `${indent}${key} = ${settings[key]};`).join('\n');
}

const pbx = `// !$*UTF8*$!
{
	archiveVersion = 1;
	classes = {
	};
	objectVersion = 56;
	objects = {

/* Begin PBXBuildFile section */
${buildFiles.join('\n')}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
${fileRefs.join('\n')}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
		${ids.frameworksPhase} /* Frameworks */ = {
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
${groups.join('\n')}
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		${ids.target} /* MayQuery */ = {
			isa = PBXNativeTarget;
			buildConfigurationList = ${ids.targetConfigList} /* Build configuration list for PBXNativeTarget "MayQuery" */;
			buildPhases = (
				${ids.sourcesPhase} /* Sources */,
				${ids.frameworksPhase} /* Frameworks */,
				${ids.resourcesPhase} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = MayQuery;
			productName = MayQuery;
			productReference = ${ids.product} /* MayQuery.app */;
			productType = "com.apple.product-type.application";
		};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		${ids.project} /* Project object */ = {
			isa = PBXProject;
			attributes = {
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 1600;
				LastUpgradeCheck = 1600;
				TargetAttributes = {
					${ids.target} = {
						CreatedOnToolsVersion = 16.0;
					};
				};
			};
			buildConfigurationList = ${ids.projectConfigList} /* Build configuration list for PBXProject "MayQuery" */;
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
				"zh-Hans",
			);
			mainGroup = ${ids.mainGroup};
			productRefGroup = ${ids.productsGroup} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				${ids.target} /* MayQuery */,
			);
		};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		${ids.resourcesPhase} /* Resources */ = {
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
${resourceBuildIds.map((id) => `\t\t\t\t${id},`).join('\n')}
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		${ids.sourcesPhase} /* Sources */ = {
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
${sourceBuildIds.map((id) => `\t\t\t\t${id},`).join('\n')}
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
		${ids.projectDebug} /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
${renderSettings(projectDebugSettings, '\t\t\t\t')}
			};
			name = Debug;
		};
		${ids.projectRelease} /* Release */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
${renderSettings(projectReleaseSettings, '\t\t\t\t')}
			};
			name = Release;
		};
		${ids.targetDebug} /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
${renderSettings(targetCommonSettings, '\t\t\t\t')}
			};
			name = Debug;
		};
		${ids.targetRelease} /* Release */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
${renderSettings(targetCommonSettings, '\t\t\t\t')}
			};
			name = Release;
		};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		${ids.projectConfigList} /* Build configuration list for PBXProject "MayQuery" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
				${ids.projectDebug} /* Debug */,
				${ids.projectRelease} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
		${ids.targetConfigList} /* Build configuration list for PBXNativeTarget "MayQuery" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
				${ids.targetDebug} /* Debug */,
				${ids.targetRelease} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
/* End XCConfigurationList section */
	};
	rootObject = ${ids.project} /* Project object */;
}
`;

fs.mkdirSync(path.dirname(PBXPROJ), { recursive: true });
fs.writeFileSync(PBXPROJ, pbx);
console.log(`wrote ${path.relative(ROOT, PBXPROJ)}`);

const schemeXml = `<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "${ids.target}"
               BuildableName = "MayQuery.app"
               BlueprintName = "MayQuery"
               ReferencedContainer = "container:MayQuery.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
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
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "${ids.target}"
            BuildableName = "MayQuery.app"
            BlueprintName = "MayQuery"
            ReferencedContainer = "container:MayQuery.xcodeproj">
         </BuildableReference>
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
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "${ids.target}"
            BuildableName = "MayQuery.app"
            BlueprintName = "MayQuery"
            ReferencedContainer = "container:MayQuery.xcodeproj">
         </BuildableReference>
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
`;
const schemePath = path.join(ROOT, 'MayQuery.xcodeproj', 'xcshareddata', 'xcschemes', 'MayQuery.xcscheme');
fs.mkdirSync(path.dirname(schemePath), { recursive: true });
fs.writeFileSync(schemePath, schemeXml);
console.log(`wrote ${path.relative(ROOT, schemePath)}`);
console.log(`swift files: ${sourceBuildIds.length}, resources: ${resourceBuildIds.length}, objects: ${registeredIds.size}`);

# 构建状态

- 状态: cancelled
- 运行: https://github.com/D5pw26rk7p-ctrl/leafread/actions/runs/50303388932
- 时间: 2026-12-18T13:18:59Z

## 日志末尾
```
Command line invocation:
    /Applications/Xcode_16.4.app/Contents/Developer/usr/bin/xcodebuild -project LeafRead.xcodeproj -scheme LeafRead -configuration Release -destination generic/platform=iOS -archivePath build/LeafRead.xcarchive CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= CODE_SIGN_ENTITLEMENTS= archive

Build settings from command line:
    CODE_SIGN_ENTITLEMENTS = 
    CODE_SIGN_IDENTITY = 
    CODE_SIGNING_ALLOWED = NO
    CODE_SIGNING_REQUIRED = NO

Resolve Package Graph

Fetching from https://github.com/weichsel/ZIPFoundation

Creating working copy of package ‘ZIPFoundation’

Checking out 0.9.21 of package ‘ZIPFoundation’


Resolved source packages:
  ZIPFoundation: https://github.com/weichsel/ZIPFoundation @ 0.9.21

note: Using codesigning identity override: 
ComputePackagePrebuildTargetDependencyGraph

Prepare packages

CreateBuildRequest

SendProjectDescription

CreateBuildOperation

ComputeTargetDependencyGraph
note: Building targets in dependency order
note: Target dependency graph (4 targets)
    Target 'LeafRead' in project 'LeafRead'
        ➜ Explicit dependency on target 'ZIPFoundation' in project 'ZIPFoundation'
    Target 'ZIPFoundation' in project 'ZIPFoundation'
        ➜ Explicit dependency on target 'ZIPFoundation' in project 'ZIPFoundation'
        ➜ Explicit dependency on target 'ZIPFoundation_ZIPFoundation' in project 'ZIPFoundation'
    Target 'ZIPFoundation' in project 'ZIPFoundation'
        ➜ Explicit dependency on target 'ZIPFoundation_ZIPFoundation' in project 'ZIPFoundation'
    Target 'ZIPFoundation_ZIPFoundation' in project 'ZIPFoundation' (no dependencies)

GatherProvisioningInputs

CreateBuildDescription

ExecuteExternalTool /Applications/Xcode_16.4.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc --version

ExecuteExternalTool /Applications/Xcode_16.4.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang -v -E -dM -isysroot /Applications/Xcode_16.4.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS18.5.sdk -x c -c /dev/null

ExecuteExternalTool /Applications/Xcode_16.4.app/Contents/Developer/usr/bin/actool --print-asset-tag-combinations --output-format xml1 /Users/runner/work/leafread/leafread/LeafRead/Resources/Assets.xcassets

ExecuteExternalTool /Applications/Xcode_16.4.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/ld -version_details

ExecuteExternalTool /Applications/Xcode_16.4.app/Contents/Developer/usr/bin/actool --version --output-format xml1

Build description signature: 7aabe300493e573924671b57fdb5103d
Build description path: /Users/runner/Library/Developer/Xcode/DerivedData/LeafRead-ckyofzbecewhhugmyjbrafpejcdh/Build/Intermediates.noindex/ArchiveIntermediates/LeafRead/IntermediateBuildFilesPath/XCBuildData/7aabe300493e573924671b57fdb5103d.xcbuilddata
CreateBuildDirectory /Users/runner/Library/Developer/Xcode/DerivedData/LeafRead-ckyofzbecewhhugmyjbrafpejcdh/Build/Intermediates.noindex/ArchiveIntermediates/LeafRead/IntermediateBuildFilesPath
    cd /Users/runner/work/leafread/leafread/LeafRead.xcodeproj
    builtin-create-build-directory /Users/runner/Library/Developer/Xcode/DerivedData/LeafRead-ckyofzbecewhhugmyjbrafpejcdh/Build/Intermediates.noindex/ArchiveIntermediates/LeafRead/IntermediateBuildFilesPath

CreateBuildDirectory /Users/runner/Library/Developer/Xcode/DerivedData/LeafRead-ckyofzbecewhhugmyjbrafpejcdh/Build/Intermediates.noindex/ArchiveIntermediates/LeafRead/InstallationBuildProductsLocation
    cd /Users/runner/work/leafread/leafread/LeafRead.xcodeproj
    builtin-create-build-directory /Users/runner/Library/Developer/Xcode/DerivedData/LeafRead-ckyofzbecewhhugmyjbrafpejcdh/Build/Intermediates.noindex/ArchiveIntermediates/LeafRead/InstallationBuildProductsLocation

CreateBuildDirectory /Users/runner/Library/Developer/Xcode/DerivedData/LeafRead-ckyofzbecewhhugmyjbrafpejcdh/Build/Intermediates.noindex/ArchiveIntermediates/LeafRead/BuildProductsPath
    cd /Users/runner/work/leafread/leafread/LeafRead.xcodeproj
    builtin-create-build-directory /Users/runner/Library/Developer/Xcode/DerivedData/LeafRead-ckyofzbecewhhugmyjbrafpejcdh/Build/Intermediates.noindex/ArchiveIntermediates/LeafRead/BuildProductsPath

ClangStatCache /Applications/Xcode_16.4.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang-stat-cache /Applications/Xcode_16.4.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS18.5.sdk /Users/runner/Library/Developer/Xcode/DerivedData/SDKStatCaches.noindex/iphoneos18.5-22F76-a529daf784b3616c7c04a36aeb7f5c05.sdkstatcache
    cd /Users/runner/work/leafread/leafread/LeafRead.xcodeproj
    /Applications/Xcode_16.4.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang-stat-cache /Applications/Xcode_16.4.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS18.5.sdk -o /Users/runner/Library/Developer/Xcode/DerivedData/SDKStatCaches.noindex/iphoneos18.5-22F76-a529daf784b3616c7c04a36aeb7f5c05.sdkstatcache
```

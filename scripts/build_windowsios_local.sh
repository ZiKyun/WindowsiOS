#!/bin/bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
mode="${1:-embedded-vpn}"
case "$mode" in
    embedded-vpn)
        spec="project-local-vpn.yml"
        project_name="WindowsiOSLocalVPN"
        name="WindowsiOSLocalVPN"
        ;;
    external-vpn)
        spec="project-local.yml"
        project_name="WindowsiOSLocal"
        name="WindowsiOSLocal"
        ;;
    sidestore)
        spec="project-local.yml"
        project_name="WindowsiOSLocal"
        name="WindowsiOSSideStore"
        ;;
    *)
        echo "Usage: $0 [embedded-vpn|external-vpn|sidestore]" >&2
        exit 2
        ;;
esac

if [[ "$mode" != sidestore && -z "${WINDOWSIOS_LOCAL_TEAM:-}" ]]; then
    echo "Set WINDOWSIOS_LOCAL_TEAM to your Apple Developer team ID before building." >&2
    exit 2
fi

cd "$repo_root"
if [[ ! -f build/ios/libwinvm.a || ! -f ios/deps/lib/libslirp.a ]]; then
    echo "Build the iOS emulator and dependencies first. See the repository README." >&2
    exit 1
fi

mkdir -p build ios/deps
staging="$(mktemp -d "$repo_root/build/local-ipa.XXXXXX")"
trap 'rm -rf "$staging"' EXIT

if [[ ! -f ios/deps/StikJIT.xcframework/ios-arm64/StikJIT.framework/StikJIT ]]; then
    curl --fail --silent --show-error --location \
        https://github.com/StikDebug/StikJIT/releases/download/2.0.1/StikJIT.xcframework.zip \
        -o "$staging/StikJIT.xcframework.zip"
    printf '%s  %s\n' c376687326a785f5ed1da8caca08adc709b56919019dd751bca059b92b175d95 \
        "$staging/StikJIT.xcframework.zip" | shasum -a 256 -c
    ditto -x -k "$staging/StikJIT.xcframework.zip" "$repo_root/ios/deps"
fi

if [[ ! -f ios/deps/idevice/libidevice_ffi.a || ! -f ios/deps/idevice/module.modulemap ]]; then
    curl --fail --silent --show-error --location \
        https://codeload.github.com/StikDebug/StikJIT/tar.gz/refs/tags/2.0.1 \
        -o "$staging/stikjit-source.tar.gz"
    printf '%s  %s\n' 7fb76ab01cc9ba11ba4df900910781bb3bf1f26dc8255e767bd8b3fb203c6bf5 \
        "$staging/stikjit-source.tar.gz" | shasum -a 256 -c
    mkdir -p ios/deps/idevice
    tar -xzf "$staging/stikjit-source.tar.gz" -C ios/deps/idevice --strip-components 2 \
        StikJIT-2.0.1/idevice/idevice.h \
        StikJIT-2.0.1/idevice/libidevice_ffi.a \
        StikJIT-2.0.1/idevice/module.modulemap
fi

xcodegen generate --spec "ios/$spec"
if [[ "$mode" == sidestore ]]; then
    build_options=(-destination generic/platform=iOS CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO)
else
    build_options=(-destination "${WINDOWSIOS_LOCAL_DESTINATION:-generic/platform=iOS}"
        -allowProvisioningUpdates "DEVELOPMENT_TEAM=${WINDOWSIOS_LOCAL_TEAM}")
fi
xcodebuild -project "ios/$project_name.xcodeproj" -scheme WindowsiOSLocal -configuration Release \
    -derivedDataPath "build/$name" "${build_options[@]}" \
    "WINDOWSIOS_LOCAL_BUNDLE_ID=${WINDOWSIOS_LOCAL_BUNDLE_ID:-com.kc.ibuhs.windowsios.local}" \
    "WINDOWSIOS_MACHINE_MANIFEST_URL=${WINDOWSIOS_MACHINE_MANIFEST_URL:-}" \
    COMPILER_INDEX_STORE_ENABLE=NO build

app="$repo_root/build/$name/Build/Products/Release-iphoneos/WindowsiOSLocal.app"
packaged_app="$staging/Payload/WindowsiOSLocal.app"
ipa_name="$name.ipa"
if [[ "$mode" != sidestore ]]; then
    codesign --verify --deep --strict "$app"
fi
mkdir "$staging/Payload"
ditto "$app" "$packaged_app"
if [[ "$mode" == sidestore ]]; then
    # SideStore currently skips ExtensionKit bundles in Extensions when rewriting IDs.
    rm -rf "$packaged_app/Extensions" "$packaged_app/Frameworks/StikJIT.framework"
    if [[ -n "$(find "$packaged_app" -name '*.appex' -print -quit)" ]]; then
        echo "The SideStore package must have no app extensions." >&2
        exit 1
    fi
    if codesign -d "$packaged_app/WindowsiOSLocal" >/dev/null 2>&1; then
        codesign --remove-signature "$packaged_app/WindowsiOSLocal"
    fi
    rm -rf "$packaged_app/_CodeSignature" "$packaged_app/embedded.mobileprovision"
    version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$packaged_app/Info.plist")"
    ipa_name="Windows-iOS-$version-SideStore.ipa"
fi

notices="$packaged_app/LicenseNotices"
mkdir -p "$notices/docs"
cp LICENSE THIRD_PARTY_NOTICES.md "$notices/"
cp -R docs/licenses "$notices/docs/"
if revision="$(git rev-parse HEAD 2>/dev/null)"; then
    {
        printf 'Source repository: https://github.com/ibuhs/WindowsiOS\n'
        printf 'Base revision: %s\n' "$revision"
        if ! git diff --quiet HEAD --; then
            printf 'This build includes local source changes.\n'
        fi
    } > "$notices/BuildSource.txt"
fi
ditto -c -k --norsrc --keepParent "$staging/Payload" "$staging/$ipa_name"
mv "$staging/$ipa_name" "$repo_root/build/$ipa_name"
echo "IPA: $repo_root/build/$ipa_name"

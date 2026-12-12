#!/bin/zsh
# Builds a universal Lattice.app, signs it, zips it, and optionally publishes a GitHub Release.
# Usage: scripts/release.sh                build dist/Lattice-<version>.zip, signed ad hoc
#        scripts/release.sh --publish      also create GitHub Release v<version> (needs gh)
#        SIGN_MODE=developer-id DEVELOPER_ID="Developer ID Application: Name (TEAMID)" \
#          NOTARY_PROFILE=lattice scripts/release.sh     sign, notarize, and staple (paid Apple account)
# The version comes from CFBundleShortVersionString in Info.plist.in.
set -euo pipefail
here=${0:A:h:h}
name=Lattice
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$here/Info.plist.in")
mode=${SIGN_MODE:-adhoc}
scratch="$HOME/Library/Developer/$name/release-build"
dist="$here/dist"
app="$dist/$name.app"
zip="$dist/$name-$version.zip"

echo "building $name $version (universal, $mode)"
swift build -c release --arch arm64 --arch x86_64 --package-path "$here" --scratch-path "$scratch"
products="$scratch/out/Products/Release"
bin="$products/$name"
[[ -x "$bin" ]] || { echo "universal binary not found at $bin"; exit 1; }
lipo -info "$bin"

rm -rf "$dist"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/$name"
sed -e "s/__BUILD__/$(date +%Y%m%d%H%M)/" "$here/Info.plist.in" > "$app/Contents/Info.plist"
[[ -f "$here/Resources/Assets.car" ]] || "$here/tools/make_icon.sh"
cp -X "$here/Resources/Assets.car" "$here/Resources/AppIcon.icns" "$app/Contents/Resources/"
# The note editor page, built from editor/ (cd editor && npm run build).
cp -R "$here/Resources/Editor" "$app/Contents/Resources/"
# SwiftPM resource bundles (the M4 editor ships as one).
for bundle in "$products"/*.bundle(N); do cp -R "$bundle" "$app/Contents/Resources/"; done
xattr -cr "$app"

case $mode in
  adhoc)
    codesign --force --sign - "$app"
    ;;
  developer-id)
    : "${DEVELOPER_ID:?set DEVELOPER_ID}" "${NOTARY_PROFILE:?set NOTARY_PROFILE}"
    codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID" "$app"
    ditto -c -k --keepParent "$app" "$zip"
    xcrun notarytool submit "$zip" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$app"
    rm -f "$zip"
    ;;
  *)
    echo "SIGN_MODE must be adhoc or developer-id"
    exit 1
    ;;
esac
codesign --verify --strict --verbose=2 "$app"
ditto -c -k --keepParent "$app" "$zip"
shasum -a 256 "$zip"
echo "built $zip"

if [[ " $* " == *" --publish "* ]]; then
  command -v gh >/dev/null || { echo "gh is not installed: brew install gh, then gh auth login"; exit 1; }
  prerelease=()
  [[ $version == 0.* ]] && prerelease=(--prerelease)
  # Notes: docs/RELEASE-NOTES-<major.minor>.md when there is one. The tag goes on the commit this zip was built from.
  notes="$here/docs/RELEASE-NOTES-${version%.*}.md"
  [[ -f $notes ]] || notes="$here/docs/INSTALL.md"
  gh release create "v$version" "$zip" --title "Lattice $version" --notes-file "$notes" \
    --target "$(git -C "$here" rev-parse HEAD)" "${prerelease[@]}"
fi

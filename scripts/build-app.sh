#!/bin/sh
# Builds build/HBO Min.app from the Swift package.
set -eu
cd "$(dirname "$0")/.."
swift build -c release
bin="$(swift build -c release --show-bin-path)/HBOMin"
app="build/HBO Min.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/HBOMin"
cp -R Resources/*.lproj "$app/Contents/Resources/"
# Makes Assets.car, plus an .icns for places that do not read it.
xcrun actool Resources/AppIcon.icon --compile "$app/Contents/Resources" --app-icon AppIcon \
  --platform macosx --minimum-deployment-target 27.0 \
  --output-partial-info-plist "$(dirname "$bin")/icon.plist" --errors --output-format human-readable-text
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleIdentifier</key><string>local.hbomin.client</string>
<key>CFBundleName</key><string>HBO Min</string>
<key>CFBundleExecutable</key><string>HBOMin</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleIconName</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.2.0</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSApplicationCategoryType</key><string>public.app-category.entertainment</string>
<key>LSMinimumSystemVersion</key><string>27.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
echo "Built $app"

# "--install" puts it in the Applications folder, in place of the version there.
if [ "${1:-}" = "--install" ]; then
  shift
  if pgrep -xq HBOMin; then
    echo "HBO Min is open. Quit it, then run this again." >&2
    exit 1
  fi
  rm -rf "/Applications/HBO Min.app"
  ditto "$app" "/Applications/HBO Min.app"
  echo "Installed /Applications/HBO Min.app"
  exit 0
fi

# "--zip <folder>" also packs it into that folder, ready to attach to a release.
if [ "${1:-}" = "--zip" ]; then
  folder="${2:?--zip needs a folder}"
  version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
  zip="$folder/HBO-Min-$version-macos-$(lipo -archs "$app/Contents/MacOS/HBOMin" | tr ' ' '-').zip"
  mkdir -p "$folder"
  rm -f "$zip"
  ditto -c -k --keepParent "$app" "$zip"
  echo "Packed $zip"
  exit 0
fi

# "--run [args]" opens the freshly built app.
if [ "${1:-}" = "--run" ]; then
  shift
  open -n "$app" --args "$@"
fi

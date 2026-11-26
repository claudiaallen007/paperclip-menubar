#!/bin/sh
set -eu
cd "$(dirname "$0")"
swift build -c release
bundle="Paperclip Menu Bar.app"
mkdir -p "$bundle/Contents/MacOS"
cp .build/release/PaperclipMenuBar "$bundle/Contents/MacOS/PaperclipMenuBar"
/usr/libexec/PlistBuddy -c 'Clear dict' "$bundle/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c 'Add :CFBundleIdentifier string com.paperclipai.menubar' "$bundle/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Add :CFBundleName string PaperclipMenuBar' "$bundle/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Add :CFBundleExecutable string PaperclipMenuBar' "$bundle/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Add :CFBundlePackageType string APPL' "$bundle/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Add :LSUIElement bool true' "$bundle/Contents/Info.plist"
codesign --force --deep --sign - "$bundle"
echo "Built $bundle"

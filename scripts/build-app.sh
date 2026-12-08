#!/bin/sh
# tab-spell.app 만들기: 릴리스 빌드 → 앱 번들 구성 → 애드혹 서명.
# 사용: ./scripts/build-app.sh   (결과: build/<APP_NAME>.app)
set -eu
cd "$(dirname "$0")/.."

# 앱 이름 (화면 표시 이름은 Sources/TabSpell/Theme.swift의 Brand.name)
APP_NAME="tab-spell"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/TabSpell"

APP="build/$APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/TabSpell"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>io.github.tabspell</string>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleExecutable</key><string>TabSpell</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleDevelopmentRegion</key><string>ko</string>
</dict>
</plist>
PLIST

# 개발자 인증서가 없으면 애드혹 서명. 다시 빌드하면 서명이 바뀌어
# 손쉬운 사용 권한을 한 번 더 켜야 할 수 있습니다.
IDENTITY="${TABSPELL_SIGN_IDENTITY:--}"
codesign --force --sign "$IDENTITY" --identifier io.github.tabspell "$APP"
echo "built: $(pwd)/$APP"

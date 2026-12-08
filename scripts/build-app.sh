#!/bin/sh
# 또박.app 만들기: 릴리스 빌드 → 앱 번들 구성 → 애드혹 서명.
# 사용: ./scripts/build-app.sh   (결과: build/<APP_NAME>.app)
set -eu
cd "$(dirname "$0")/.."

# 앱 이름 (화면 표시 이름은 Sources/TabSpell/Theme.swift의 Brand.name)
APP_NAME="${TABSPELL_APP_NAME:-또박}"
# 번들 id는 이름을 바꿔도 그대로 둡니다 (키체인·손쉬운 사용 권한이 여기에 묶임).
BUNDLE_ID="${TABSPELL_BUNDLE_ID:-io.github.tabspell}"
OUT="${TABSPELL_OUT:-build}"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/TabSpell"

APP="$OUT/$APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/TabSpell"

# 메뉴바 아이콘 (템플릿 PDF: 준비됨 / 준비 안 됨)
cp Resources/MenuBarIconTemplate.pdf Resources/MenuBarIconTemplate-notready.pdf "$APP/Contents/Resources/"

# 앱 아이콘 (로고 1-C-4)
ICON_KEY=""
if [ -f Resources/AppIcon.icns ]; then
  cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
  ICON_KEY="<key>CFBundleIconFile</key><string>AppIcon</string>"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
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
  $ICON_KEY
</dict>
</plist>
PLIST

# 개발자 인증서가 없으면 애드혹 서명. 다시 빌드하면 서명이 바뀌어
# 손쉬운 사용 권한을 한 번 더 켜야 할 수 있습니다.
IDENTITY="${TABSPELL_SIGN_IDENTITY:--}"
codesign --force --sign "$IDENTITY" --identifier "$BUNDLE_ID" "$APP"
echo "built: $(cd "$(dirname "$APP")" && pwd)/$(basename "$APP")"

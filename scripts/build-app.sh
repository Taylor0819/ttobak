#!/bin/sh
# 또박.app을 한 번에 만듭니다: 테스트 → 릴리스 빌드 → 앱 번들(이름·아이콘·버전) → 서명 → 확인.
#
#   ./scripts/build-app.sh            결과: build/또박.app
#   ./scripts/build-app.sh --clean    SwiftPM 빌드 캐시(.build)까지 지우고 처음부터
#
# 바꿀 수 있는 값(환경 변수, 보통은 쓰지 않음):
#   TABSPELL_SIGN_IDENTITY  서명 인증서 이름 (없으면 애드혹 서명)
#   TABSPELL_OUT            결과 폴더 (기본 build)
#   TABSPELL_BUNDLE_ID      번들 id (기본 io.github.tabspell — 미리보기용 따로 빌드할 때만 바꿈)
#   TABSPELL_SKIP_TESTS=1   테스트 건너뛰기
set -eu
cd "$(dirname "$0")/.."

APP_NAME="${TABSPELL_APP_NAME:-또박}"                 # 화면 이름은 Sources/TabSpell/Theme.swift의 Brand.name
BUNDLE_ID="${TABSPELL_BUNDLE_ID:-io.github.tabspell}" # 이름을 바꿔도 그대로 (키체인·권한이 여기에 묶임)
OUT="${TABSPELL_OUT:-build}"
VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
COMMIT="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"

if [ "${1:-}" = "--clean" ]; then
  echo "▸ 빌드 캐시 지우기"
  rm -rf .build
fi

if [ "${TABSPELL_SKIP_TESTS:-}" != "1" ]; then
  echo "▸ 테스트"
  LOG="$(mktemp)"
  if ! swift test >"$LOG" 2>&1; then cat "$LOG"; echo "테스트 실패 — 빌드를 멈춥니다."; exit 1; fi
  grep -E "Executed [0-9]+ tests" "$LOG" | tail -1
  rm -f "$LOG"
fi

echo "▸ 릴리스 빌드"
swift build -c release >/dev/null
BIN="$(swift build -c release --show-bin-path)/TabSpell"

APP="$OUT/$APP_NAME.app"
echo "▸ 앱 번들: $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/TabSpell"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Resources/MenuBarIconTemplate.pdf Resources/MenuBarIconTemplate-notready.pdf "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleExecutable</key><string>TabSpell</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>TabSpellCommit</key><string>$COMMIT</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleDevelopmentRegion</key><string>ko</string>
</dict>
</plist>
PLIST

# 개발자 인증서가 없으면 애드혹 서명. 다시 빌드하면 서명이 바뀌어
# 손쉬운 사용 권한을 한 번 더 켜야 합니다.
IDENTITY="${TABSPELL_SIGN_IDENTITY:--}"
echo "▸ 서명 (${IDENTITY})"
codesign --force --sign "$IDENTITY" --identifier "$BUNDLE_ID" "$APP" 2>&1 | grep -v "replacing existing signature" || true

echo "▸ 확인"
plutil -lint "$APP/Contents/Info.plist" >/dev/null
codesign --verify --strict "$APP"
for f in MacOS/TabSpell Resources/AppIcon.icns Resources/MenuBarIconTemplate.pdf Resources/MenuBarIconTemplate-notready.pdf; do
  [ -e "$APP/Contents/$f" ] || { echo "빠짐: $f"; exit 1; }
done
CDHASH="$(codesign -dvvv "$APP" 2>&1 | sed -n 's/^CDHash=//p')"
echo "built: $(cd "$(dirname "$APP")" && pwd)/$(basename "$APP")"
echo "       $APP_NAME $VERSION ($BUILD_NUMBER, $COMMIT) · $BUNDLE_ID · cdhash $CDHASH"

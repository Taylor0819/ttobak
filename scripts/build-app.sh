#!/bin/sh
# 또박.app을 한 번에 만듭니다: 테스트 → 릴리스 빌드 → 앱 번들(이름·아이콘·버전) → 서명 → 확인.
#
#   ./scripts/build-app.sh            결과: build/또박.app
#   ./scripts/build-app.sh --clean    SwiftPM 빌드 캐시(.build)까지 지우고 처음부터
#   ./scripts/build-app.sh --install  만든 뒤 /Applications/또박.app으로 옮겨 설치하고 실행 (켜져 있던 또박은 종료)
#   ./scripts/build-app.sh --dmg      배포용: 애플 칩·인텔 겸용으로 만들고 build/Ttobak.dmg까지
#
# 바꿀 수 있는 값(환경 변수, 보통은 쓰지 않음):
#   TTOBAK_SIGN_IDENTITY  서명 인증서 이름 (없으면 애드혹 서명)
#   TTOBAK_OUT            결과 폴더 (기본 build)
#   TTOBAK_BUNDLE_ID      번들 id (기본 io.github.ttobak — 미리보기용 따로 빌드할 때만 바꿈)
#   TTOBAK_SKIP_TESTS=1   테스트 건너뛰기
set -eu
cd "$(dirname "$0")/.."

APP_NAME="${TTOBAK_APP_NAME:-또박}"                 # 화면 이름은 Sources/Ttobak/Theme.swift의 Brand.name
BUNDLE_ID="${TTOBAK_BUNDLE_ID:-io.github.ttobak}"  # 손쉬운 사용 권한이 여기에 묶임 (바꾸면 다시 허락)
OUT="${TTOBAK_OUT:-build}"
VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
COMMIT="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"

CLEAN=0; INSTALL=0; DMG=0
for arg in "$@"; do
  case "$arg" in
    --clean) CLEAN=1 ;;
    --install) INSTALL=1 ;;
    --dmg) DMG=1 ;;
    *) echo "모르는 옵션: $arg (--clean, --install, --dmg)"; exit 2 ;;
  esac
done

if [ "$CLEAN" = 1 ]; then
  echo "▸ 빌드 캐시 지우기"
  rm -rf .build
fi

if [ "${TTOBAK_SKIP_TESTS:-}" != "1" ]; then
  echo "▸ 테스트"
  LOG="$(mktemp)"
  if ! swift test >"$LOG" 2>&1; then cat "$LOG"; echo "테스트 실패 — 빌드를 멈춥니다."; exit 1; fi
  grep -E "Executed [0-9]+ tests" "$LOG" | tail -1
  rm -f "$LOG"
fi

echo "▸ 릴리스 빌드"
ARCHS=""
[ "$DMG" = 1 ] && ARCHS="--arch arm64 --arch x86_64"
swift build -c release $ARCHS >/dev/null
BIN="$(swift build -c release $ARCHS --show-bin-path)/Ttobak"

APP="$OUT/$APP_NAME.app"
echo "▸ 앱 번들: $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Ttobak"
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
  <key>CFBundleExecutable</key><string>Ttobak</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
  <key>TtobakCommit</key><string>$COMMIT</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleDevelopmentRegion</key><string>ko</string>
</dict>
</plist>
PLIST

# 개발자 인증서가 없으면 애드혹 서명. 다시 빌드하면 서명이 바뀌어
# 손쉬운 사용 권한을 한 번 더 켜야 합니다.
IDENTITY="${TTOBAK_SIGN_IDENTITY:--}"
echo "▸ 서명 (${IDENTITY})"
# --options runtime(강화된 런타임): 다른 프로그램이 또박에 코드를 끼워 넣어 손쉬운 사용 권한을 빌려 쓰지 못하게.
codesign --force --options runtime --sign "$IDENTITY" --identifier "$BUNDLE_ID" "$APP" 2>&1 | grep -v "replacing existing signature" || true

echo "▸ 확인"
plutil -lint "$APP/Contents/Info.plist" >/dev/null
codesign --verify --strict "$APP"
for f in MacOS/Ttobak Resources/AppIcon.icns Resources/MenuBarIconTemplate.pdf Resources/MenuBarIconTemplate-notready.pdf; do
  [ -e "$APP/Contents/$f" ] || { echo "빠짐: $f"; exit 1; }
done
CDHASH="$(codesign -dvvv "$APP" 2>&1 | sed -n 's/^CDHash=//p')"
echo "built: $(cd "$(dirname "$APP")" && pwd)/$(basename "$APP")"
echo "       $APP_NAME $VERSION ($BUILD_NUMBER, $COMMIT) · $BUNDLE_ID · cdhash $CDHASH"

if [ "$DMG" = 1 ]; then
  IMAGE="$OUT/Ttobak.dmg"
  echo "▸ 설치 파일: $IMAGE"
  STAGE="$(mktemp -d)"
  ditto "$APP" "$STAGE/$APP_NAME.app"
  ln -s /Applications "$STAGE/Applications"          # 창에서 끌어다 놓으면 설치
  hdiutil create -quiet -ov -volname "$APP_NAME" -srcfolder "$STAGE" -format UDZO "$IMAGE"
  rm -rf "$STAGE"
fi

if [ "$INSTALL" = 1 ]; then
  DEST="/Applications/$APP_NAME.app"
  echo "▸ 설치: $DEST"
  osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
  sleep 1
  rm -rf "$DEST"
  ditto "$APP" "$DEST"
  open "$DEST"
  echo "       설치하고 실행했습니다. 다시 빌드한 앱이면 서명이 바뀌어 손쉬운 사용을 한 번 더 켜야 합니다."
fi

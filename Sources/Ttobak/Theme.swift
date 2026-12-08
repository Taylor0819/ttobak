import AppKit
import SwiftUI

/// 앱 이름. 화면에 보이는 이름은 모두 여기서 가져옵니다 (번들 이름은 scripts/build-app.sh의 APP_NAME).
enum Brand {
    static let name = "또박"
    /// HTTP 헤더(OpenRouter X-Title)처럼 ASCII만 되는 곳에 쓰는 이름.
    static let asciiName = "Ttobak"
}

/// 시안 ② 쪽빛: 흰 바탕 + 쪽빛(#2F55D4) + 회색. 디자인을 바꿀 때는 이 파일만 고칩니다.
/// 지금은 밝은 화면만 씁니다(AppDelegate에서 aqua로 고정).
enum Theme {
    // MARK: 색 (AppKit)
    static let accent = NSColor(srgbRed: 0x2F / 255, green: 0x55 / 255, blue: 0xD4 / 255, alpha: 1)
    static let accentTint = accent.withAlphaComponent(0.11)    // 고친 글자 바탕
    static let accentWash = accent.withAlphaComponent(0.055)   // 안내 상자, 불러오는 줄 바탕
    static let ink = NSColor(srgbRed: 0x1D / 255, green: 0x1D / 255, blue: 0x1F / 255, alpha: 1)
    static let ink2 = NSColor(srgbRed: 0x6E / 255, green: 0x6E / 255, blue: 0x73 / 255, alpha: 1)
    static let ink3 = NSColor(srgbRed: 0xA1 / 255, green: 0xA1 / 255, blue: 0xA6 / 255, alpha: 1)
    static let panelBackground = NSColor.white
    static let footLine = NSColor(srgbRed: 0xF0 / 255, green: 0xF0 / 255, blue: 0xF2 / 255, alpha: 1)
    static let segmentBackground = NSColor(srgbRed: 0xEF / 255, green: 0xEF / 255, blue: 0xF1 / 255, alpha: 1)
    static let keyBorder = NSColor(srgbRed: 0xD4 / 255, green: 0xD4 / 255, blue: 0xD8 / 255, alpha: 1)
    static let errorRing = NSColor(srgbRed: 0x8E / 255, green: 0x8E / 255, blue: 0x93 / 255, alpha: 1)

    // MARK: 색 (SwiftUI)
    static let accentC = Color(nsColor: accent)
    static let accentTintC = Color(nsColor: accentTint)
    static let accentWashC = Color(nsColor: accentWash)
    static let pendingDot = Color(red: 0xC7 / 255, green: 0xC7 / 255, blue: 0xCC / 255)
    static let errorIconC = Color(nsColor: errorRing)
    static let inkC = Color(nsColor: ink)
    static let ink2C = Color(nsColor: ink2)
    static let ink3C = Color(nsColor: ink3)
    static let sideBackground = Color(red: 0xF6 / 255, green: 0xF6 / 255, blue: 0xF7 / 255)
    static let groupBackground = Color(red: 0xF6 / 255, green: 0xF6 / 255, blue: 0xF7 / 255)
    static let groupLine = Color(red: 0xE9 / 255, green: 0xE9 / 255, blue: 0xEC / 255)
    static let cardLine = Color(red: 0xE6 / 255, green: 0xE6 / 255, blue: 0xEA / 255)
    static let segmentBackgroundC = Color(nsColor: segmentBackground)
    static let iconTile = Color(red: 0xF3 / 255, green: 0xF3 / 255, blue: 0xF5 / 255)

    // MARK: 글꼴 (SF Pro + Apple SD Gothic Neo = 시스템 글꼴, 키는 SF Mono)
    static let bodyFont = NSFont.systemFont(ofSize: 15)
    static let bodyMediumFont = NSFont.systemFont(ofSize: 15, weight: .medium)
    static let deletedFont = NSFont.systemFont(ofSize: 13)
    static let messageFont = NSFont.systemFont(ofSize: 14)
    static let segmentFont = NSFont.systemFont(ofSize: 12, weight: .medium)
    static let smallFont = NSFont.systemFont(ofSize: 12)
    static let switchFont = NSFont.systemFont(ofSize: 11.5)
    static let keyFont = NSFont.monospacedSystemFont(ofSize: 11, weight: .medium)
    static let keyFontC = Font.system(size: 11, weight: .medium, design: .monospaced)
    static let titleFontC = Font.system(size: 19, weight: .semibold)
    static let subFontC = Font.system(size: 13)
    static let capFontC = Font.system(size: 12)

    // MARK: 패널 크기·간격·모서리
    static let panelWidth: CGFloat = 440
    static let panelMaxBodyHeight: CGFloat = 260
    static let panelCornerRadius: CGFloat = 12
    static let panelGapBelowField: CGFloat = 6
    static let panelBodyInsetX: CGFloat = 14
    static let segmentCornerRadius: CGFloat = 7
    static let keyCornerRadius: CGFloat = 4

    // MARK: 창
    static let settingsSize = CGSize(width: 600, height: 770)
    static let onboardingSize = CGSize(width: 920, height: 600)
    static let sidebarWidth: CGFloat = 178
    static let controlCornerRadius: CGFloat = 6
    static let groupCornerRadius: CGFloat = 10
}

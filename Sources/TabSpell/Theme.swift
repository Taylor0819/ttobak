import AppKit
import SwiftUI

/// 앱 이름. 화면에 보이는 이름은 모두 여기서 가져옵니다 (번들 이름은 scripts/build-app.sh의 APP_NAME).
enum Brand {
    static let name = "tab-spell"
}

/// 색·글꼴·간격·모서리. 디자인을 바꿀 때는 이 파일만 고칩니다.
enum Theme {
    // 색
    static let correctAccent = NSColor.systemGreen       // ‘맞춤법’ 표시
    static let refineAccent = NSColor.systemPurple       // ‘AI 정제’ 표시
    static let neutralAccent = NSColor.systemGray        // 안내 메시지
    static let insertBackground = NSColor.systemGreen.withAlphaComponent(0.28)
    static let deleteForeground = NSColor.systemRed
    static let errorForeground = NSColor.systemRed
    static let okForeground = NSColor.systemGreen
    static let text = NSColor.labelColor
    static let secondaryText = NSColor.secondaryLabelColor
    static let hintText = NSColor.tertiaryLabelColor
    static let panelBorder = NSColor.separatorColor
    static let panelMaterial = NSVisualEffectView.Material.popover

    // 글꼴
    static let bodyFont = NSFont.systemFont(ofSize: 14)
    static let deletedFont = NSFont.systemFont(ofSize: 12)
    static let deletedSpaceFont = NSFont.systemFont(ofSize: 13, weight: .bold)
    static let messageFont = NSFont.systemFont(ofSize: 13)
    static let badgeFont = NSFont.systemFont(ofSize: 11, weight: .semibold)
    static let statusFont = NSFont.systemFont(ofSize: 12)
    static let hintFont = NSFont.systemFont(ofSize: 11)

    // 크기·간격·모서리 (패널)
    static let panelWidth: CGFloat = 440
    static let panelMaxBodyHeight: CGFloat = 260
    static let panelCornerRadius: CGFloat = 10
    static let panelPadding: CGFloat = 12
    static let panelGapBelowField: CGFloat = 6
    static let badgeCornerRadius: CGFloat = 4
    static let badgeMinWidth: CGFloat = 54
    static let badgeHeight: CGFloat = 18

    // 창 (설정·처음 안내)
    static let settingsSize = CGSize(width: 460, height: 400)
    static let onboardingSize = CGSize(width: 500, height: 470)
    static let windowPadding: CGFloat = 24
}

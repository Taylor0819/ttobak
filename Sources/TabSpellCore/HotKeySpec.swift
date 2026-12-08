import Foundation

/// 전역 단축키: 가상 키코드 + Carbon 수정키 마스크.
public struct HotKeySpec: Equatable, Sendable {
    // Carbon 수정키 값 (Events.h): cmdKey 1<<8, shiftKey 1<<9, optionKey 1<<11, controlKey 1<<12
    public static let cmd: UInt32 = 1 << 8
    public static let shift: UInt32 = 1 << 9
    public static let option: UInt32 = 1 << 11
    public static let control: UInt32 = 1 << 12

    public var keyCode: UInt32
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// 기본값 ⌃⌥K. ⌃Space·⌃⌥Space(입력 소스 전환), ⌘Space(Spotlight)를 피했습니다.
    public static let `default` = HotKeySpec(keyCode: 40, modifiers: control | option)

    /// 수정키가 하나도 없거나 Shift만 있으면 평소 타이핑과 겹치므로 받지 않습니다.
    public var isUsable: Bool {
        modifiers & (Self.cmd | Self.option | Self.control) != 0 && Self.keyNames[keyCode] != nil
    }

    public var display: String {
        var s = ""
        if modifiers & Self.control != 0 { s += "⌃" }
        if modifiers & Self.option != 0 { s += "⌥" }
        if modifiers & Self.shift != 0 { s += "⇧" }
        if modifiers & Self.cmd != 0 { s += "⌘" }
        return s + (Self.keyNames[keyCode] ?? "키\(keyCode)")
    }

    /// ANSI 배열 기준 키 이름. 한글 입력 중에도 같은 키코드라 배열과 무관하게 동작합니다.
    public static let keyNames: [UInt32: String] = [
        0: "A", 11: "B", 8: "C", 2: "D", 14: "E", 3: "F", 5: "G", 4: "H", 34: "I", 38: "J",
        40: "K", 37: "L", 46: "M", 45: "N", 31: "O", 35: "P", 12: "Q", 15: "R", 1: "S", 17: "T",
        32: "U", 9: "V", 13: "W", 7: "X", 16: "Y", 6: "Z",
        29: "0", 18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9",
        49: "Space", 36: "Return", 50: "`", 27: "-", 24: "=", 33: "[", 30: "]", 42: "\\",
        41: ";", 39: "'", 43: ",", 47: ".", 44: "/",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]
}

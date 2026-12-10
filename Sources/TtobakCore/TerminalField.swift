/// 터미널의 입력칸인지. 터미널에 친 글은 입력칸에 남지 않고 안쪽 프로그램으로 바로 넘어가서 읽을 수 없습니다.
public enum TerminalField {
    /// 맥 터미널 앱. 이 앱들은 입력칸의 값으로 화면 전체를 내주기도 해서, 선택 없이는 읽지 않습니다.
    static let apps: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty",
        "dev.warp.Warp-Stable", "net.kovidgoyal.kitty", "org.alacritty", "com.github.wez.wezterm",
    ]

    /// `domClasses`와 `description`은 웹 기반 앱(Hide, Orca, VS Code 등)의 터미널 부품 xterm.js를 알아보는 값입니다.
    public static func isTerminal(domClasses: [String], description: String, bundleID: String) -> Bool {
        domClasses.contains("xterm-helper-textarea") || description == "Terminal input" || apps.contains(bundleID)
    }
}

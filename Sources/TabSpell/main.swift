import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)   // 독(Dock) 아이콘 없이 메뉴바에만
if let dir = ProcessInfo.processInfo.environment["TABSPELL_GALLERY"] {
    MainActor.assumeIsolated { Gallery.run(into: dir) }   // 화면 미리보기만 그리고 끝냄
}
let delegate = AppDelegate()
app.delegate = delegate
app.run()

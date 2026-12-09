import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)   // 독(Dock) 아이콘 없이 메뉴바에만
if let dir = ProcessInfo.processInfo.environment["TTOBAK_GALLERY"] {
    MainActor.assumeIsolated { Gallery.run(into: dir) }   // 화면 미리보기만 그리고 끝냄
}
if ProcessInfo.processInfo.environment["TTOBAK_EDITTEST"] == "1" {      // 입력칸 단축키 자동 확인만 하고 끝냄
    let withMenu = ProcessInfo.processInfo.environment["TTOBAK_EDITTEST_NOMENU"] != "1"
    DispatchQueue.main.async { MainActor.assumeIsolated { EditSelfTest.run(withMenu: withMenu) }; exit(0) }
    app.run()
}
let delegate = AppDelegate()
app.delegate = delegate
app.run()

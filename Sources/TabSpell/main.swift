import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // 독(Dock) 아이콘 없이 메뉴바에만
app.run()

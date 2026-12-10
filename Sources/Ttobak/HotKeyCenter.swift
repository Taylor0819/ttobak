import Carbon.HIToolbox
import Foundation

/// Carbon RegisterEventHotKey 래퍼. 등록된 키는 다른 앱에 전달되지 않고 여기서 소비됩니다.
/// 입력 모니터링 권한이 필요 없습니다. Tab·Esc는 패널이 떠 있을 때만, ← →는 AI 정제가 보일 때만 등록합니다.
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    enum ID: UInt32 { case trigger = 1, apply = 2, dismiss = 3, previousTone = 4, nextTone = 5 }

    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var handlers: [UInt32: () -> Void] = [:]
    private var installed = false

    private func install() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            DispatchQueue.main.async { HotKeyCenter.shared.handlers[id]?() }
            return noErr
        }, 1, &spec, nil, nil)
    }

    @discardableResult
    func register(_ id: ID, keyCode: UInt32, modifiers: UInt32, handler: @escaping () -> Void) -> Bool {
        install()
        unregister(id)
        var ref: EventHotKeyRef?
        let hkid = EventHotKeyID(signature: OSType(0x5442_5350), id: id.rawValue) // 'TBSP'
        let status = RegisterEventHotKey(keyCode, modifiers, hkid, GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else { return false }
        refs[id.rawValue] = ref
        handlers[id.rawValue] = handler
        return true
    }

    func unregister(_ id: ID) {
        if let r = refs.removeValue(forKey: id.rawValue) { UnregisterEventHotKey(r) }
        handlers[id.rawValue] = nil
    }

    func isRegistered(_ id: ID) -> Bool { refs[id.rawValue] != nil }
}

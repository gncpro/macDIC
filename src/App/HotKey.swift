import AppKit
import Carbon

/// 사용자가 정한 단축키. 자판 배열과 관계없이 같은 자리의 키를 가리키도록 키 번호로 저장한다.
struct HotKey: Codable, Equatable {
    let keyCode: UInt32, modifiers: UInt32   // modifiers는 Carbon 값

    init(keyCode: UInt32, modifiers: UInt32) { (self.keyCode, self.modifiers) = (keyCode, modifiers) }

    init(_ event: NSEvent) {
        let table: [(NSEvent.ModifierFlags, Int)] = [(.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey)]
        self.init(keyCode: UInt32(event.keyCode), modifiers: UInt32(table.filter { event.modifierFlags.contains($0.0) }.reduce(0) { $0 | $1.1 }))
    }

    /// 화면에 보이는 표기. 예: ⌃⌥D
    var label: String {
        let marks: [(Int, String)] = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return marks.filter { modifiers & UInt32($0.0) != 0 }.map(\.1).joined() + Self.name(of: Int(keyCode))
    }

    /// 쓸 수 없는 단축키이면 이유를 돌려준다.
    var problem: String? {
        let needed = UInt32(controlKey | optionKey | cmdKey)
        if modifiers & needed == 0, !Self.functionKeys.keys.contains(Int(keyCode)) { return loc("⌃, ⌥, ⌘ 가운데 하나 이상을 함께 누르세요.") }
        // ⌘C 같은 키를 가져가면 모든 앱에서 복사가 되지 않는다.
        if modifiers == UInt32(cmdKey) || modifiers == UInt32(cmdKey | shiftKey), !Self.functionKeys.keys.contains(Int(keyCode)) {
            return loc("%@는 다른 앱의 메뉴 단축키와 겹치기 쉽습니다. ⌃나 ⌥를 함께 쓰세요.", label)
        }
        return Self.isUsedBySystem(self) ? loc("%@는 macOS가 쓰는 단축키입니다. 다른 키를 고르세요.", label) : nil
    }

    static func isUsedBySystem(_ key: HotKey) -> Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let all = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        let mask = UInt32(controlKey | optionKey | shiftKey | cmdKey)
        return all.contains { h in
            h[kHISymbolicHotKeyEnabled] as? Bool == true && (h[kHISymbolicHotKeyCode] as? Int).map { UInt32(truncatingIfNeeded: $0) } == key.keyCode
                && (h[kHISymbolicHotKeyModifiers] as? Int).map { UInt32(truncatingIfNeeded: $0) & mask } == key.modifiers
        }
    }

    private static let functionKeys: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
        kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20"]
    private static let namedKeys: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_ANSI_KeypadEnter: "⌅", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟"]

    /// 한글 입력 상태에서도 영문 자판 글자로 표시한다.
    private static func name(of code: Int) -> String {
        if let n = functionKeys[code] ?? namedKeys[code] { return n }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return loc("키 %d", code) }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0, chars = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes {
            UCKeyTranslate($0.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                           OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, chars.count, &length, &chars)
        }
        return status == noErr && length > 0 ? String(utf16CodeUnits: chars, count: length).uppercased() : loc("키 %d", code)
    }
}

/// 어느 앱에서든 동작하는 단축키를 등록하고 저장한다. 손쉬운 사용 권한은 필요 없다.
@MainActor final class HotKeyCenter: ObservableObject {
    @Published private(set) var current: HotKey?
    @Published private(set) var message = ""
    var onPress: () -> Void = {}
    private var ref: EventHotKeyRef?
    private let defaults: UserDefaults
    private static let storeKey = "openHotKey"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, me in
            let center = Unmanaged<HotKeyCenter>.fromOpaque(me!).takeUnretainedValue()
            MainActor.assumeIsolated { center.onPress() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        if let saved = defaults.data(forKey: Self.storeKey).flatMap({ try? JSONDecoder().decode(HotKey.self, from: $0) }) {
            current = saved
            if !register(saved) { message = loc("%@를 다른 앱이 쓰고 있어 지금은 동작하지 않습니다.", saved.label) }
        }
    }

    /// 새 단축키로 바꾼다. 쓸 수 없으면 원래 단축키를 그대로 두고 false를 돌려준다.
    @discardableResult func change(to key: HotKey?) -> Bool {
        if let key, let problem = key.problem { message = problem; resume(); return false }
        suspend()
        guard let key else {
            (current, message) = (nil, "")
            defaults.removeObject(forKey: Self.storeKey)
            return true
        }
        guard register(key) else { message = loc("%@는 다른 앱이 쓰고 있습니다. 다른 키를 고르세요.", key.label); resume(); return false }
        (current, message) = (key, "")
        defaults.set(try? JSONEncoder().encode(key), forKey: Self.storeKey)
        return true
    }

    /// 새 키를 입력받는 동안에는 지금 단축키가 동작하지 않게 한다.
    func suspend() { if let ref { UnregisterEventHotKey(ref) }; ref = nil }
    func resume() { if ref == nil, let current { _ = register(current) } }

    private func register(_ key: HotKey) -> Bool {
        RegisterEventHotKey(key.keyCode, key.modifiers, EventHotKeyID(signature: 0x6D444943, id: 1), GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &ref) == noErr
    }
}

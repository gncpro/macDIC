import Carbon
import Foundation

/// 이 Mac에서 켜 둔 키보드(입력 소스). 메인 스레드에서만 쓴다.
@MainActor enum Keyboard {
    static var available: [(id: String, name: String)] {
        sources([kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource!, kTISPropertyInputSourceIsSelectCapable: true]).compactMap { s in
            text(s, kTISPropertyInputSourceID).map { ($0, text(s, kTISPropertyLocalizedName) ?? $0) }
        }
    }
    static var current: String? { text(TISCopyCurrentKeyboardInputSource().takeRetainedValue(), kTISPropertyInputSourceID) }
    /// 이 Mac에서 영어를 입력하는 키보드. 여럿이면 가장 최근에 쓴 것을 macOS가 골라 준다. 이름을 코드에 정해 두지 않는다.
    static var english: String? { TISCopyInputSourceForLanguage("en" as CFString).flatMap { text($0.takeRetainedValue(), kTISPropertyInputSourceID) } }
    static func select(_ id: String) { if let s = sources([kTISPropertyInputSourceID: id]).first { TISSelectInputSource(s) } }

    private static func sources(_ filter: [CFString: Any]) -> [TISInputSource] { TISCreateInputSourceList(filter as CFDictionary, false)?.takeRetainedValue() as? [TISInputSource] ?? [] }
    private static func text(_ s: TISInputSource, _ key: CFString) -> String? { TISGetInputSourceProperty(s, key).map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String } }
}

/// 빠른 검색창을 열 때 정해 둔 키보드로 바꾸고, 닫을 때 원래 키보드로 되돌린다. 창이 열려 있는 동안에는 자유롭게 바꿀 수 있다.
@MainActor final class ForcedKeyboard: ObservableObject {
    static let none = "none"   // 바꾸지 않음
    @Published var id: String { didSet { defaults.set(id, forKey: Self.storeKey) } }
    private var before: String?
    /// 검색창에서 비교 창으로 넘어가는 중이면 앱을 떠날 때까지 키보드를 유지한다.
    var isHandedOver = false
    private let defaults: UserDefaults, current: @MainActor () -> String?, select: @MainActor (String) -> Void
    private static let storeKey = "quickKeyboard"

    /// 저장한 값이 없으면(설치 후 첫 실행) 시스템의 영어 키보드를 한 번만 찾아 저장한다. 그 뒤로는 저장한 값만 쓴다.
    init(defaults: UserDefaults = .standard, findEnglish: @MainActor () -> String? = { Keyboard.english }, current: @escaping @MainActor () -> String? = { Keyboard.current }, select: @escaping @MainActor (String) -> Void = { Keyboard.select($0) }) {
        (self.defaults, self.current, self.select) = (defaults, current, select)
        id = defaults.string(forKey: Self.storeKey) ?? Self.none
        if defaults.string(forKey: Self.storeKey) == nil, let english = findEnglish() { id = english; defaults.set(english, forKey: Self.storeKey) }
    }

    func begin() {
        guard before == nil, id != Self.none else { return }
        before = current()
        if before != id { select(id) }
    }

    /// 큰 창에서 검색창으로 돌아올 때. 정한 키보드로 다시 바꾸되, 닫을 때 되돌릴 키보드는 처음 것을 그대로 둔다.
    func resume() {
        isHandedOver = false
        if before == nil { begin() } else if id != Self.none, current() != id { select(id) }
    }

    func end() {
        isHandedOver = false
        guard let old = before else { return }
        before = nil
        if current() != old { select(old) }
    }

    /// 설정과 메뉴에 보일 목록. 시스템에서 켜 둔 키보드를 그대로 따른다. 고른 뒤에 끈 키보드도 무엇을 골랐는지 알 수 있게 남긴다.
    var choices: [(id: String, name: String)] {
        let all = Keyboard.available, known = id == Self.none || all.contains { $0.id == id }
        return [(Self.none, loc("바꾸지 않음"))] + all + (known ? [] : [(id, id)])
    }
}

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
    /// 단추에 보일 짧은 이름. 키보드가 입력하는 첫 언어를 따른다.
    static func label(_ id: String) -> String {
        let languages = sources([kTISPropertyInputSourceID: id]).first.flatMap { TISGetInputSourceProperty($0, kTISPropertyInputSourceLanguages) }.map { Unmanaged<CFArray>.fromOpaque($0).takeUnretainedValue() as? [String] ?? [] }
        let code = languages?.first.map { String($0.prefix { $0 != "-" }) } ?? ""
        return ["ko": "한", "ja": "あ", "zh": "中"][code] ?? (code.isEmpty ? "⌨︎" : code.uppercased())
    }
    static func select(_ id: String) { if let s = sources([kTISPropertyInputSourceID: id]).first { TISSelectInputSource(s) } }

    private static func sources(_ filter: [CFString: Any]) -> [TISInputSource] { TISCreateInputSourceList(filter as CFDictionary, false)?.takeRetainedValue() as? [TISInputSource] ?? [] }
    private static func text(_ s: TISInputSource, _ key: CFString) -> String? { TISGetInputSourceProperty(s, key).map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String } }
}

/// 시스템에서 키보드를 바꾸거나 더하고 지운 것을 알려 준다. 검색창은 다른 앱을 앞에 둔 채 뜨므로, 이 앱이 앞에 없어도 바로 받게 한다.
@MainActor private final class KeyboardWatch: NSObject {
    var onChange: () -> Void = {}
    override init() {
        super.init()
        for name in [kTISNotifySelectedKeyboardInputSourceChanged, kTISNotifyEnabledKeyboardInputSourcesChanged] {
            DistributedNotificationCenter.default().addObserver(self, selector: #selector(changed), name: Notification.Name(name! as String), object: nil, suspensionBehavior: .deliverImmediately)
        }
    }
    /// 알림을 받은 순간에는 목록이 아직 예전 것일 수 있어 조금 뒤에 한 번 더 본다.
    @objc private func changed() {
        onChange()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.onChange() }
    }
}

/// 빠른 검색창을 열 때 정해 둔 키보드로 바꾸고, 닫을 때 원래 키보드로 되돌린다. 창이 열려 있는 동안에는 자유롭게 바꿀 수 있다.
@MainActor final class ForcedKeyboard: ObservableObject {
    static let none = "none"   // 바꾸지 않음
    @Published var id: String { didSet { defaults.set(id, forKey: Self.storeKey) } }
    @Published private(set) var active: String?   // 지금 쓰는 키보드. 다른 방법으로 바꿔도 따라간다.
    @Published private(set) var list: [(id: String, name: String)] = []   // 시스템에 켜 둔 키보드. 앱이 켜진 동안 더하거나 지워도 따라간다.
    private var before: String?
    /// 검색창에서 비교 창으로 넘어가는 중이면 앱을 떠날 때까지 키보드를 유지한다.
    var isHandedOver = false
    private let defaults: UserDefaults, current: @MainActor () -> String?, select: @MainActor (String) -> Void, available: @MainActor () -> [(id: String, name: String)]
    private let watch = KeyboardWatch()
    private static let storeKey = "quickKeyboard"

    /// 저장한 값이 없으면(설치 후 첫 실행) 시스템의 영어 키보드를 한 번만 찾아 저장한다. 그 뒤로는 저장한 값만 쓴다.
    init(defaults: UserDefaults = .standard, findEnglish: @MainActor () -> String? = { Keyboard.english }, current: @escaping @MainActor () -> String? = { Keyboard.current }, select: @escaping @MainActor (String) -> Void = { Keyboard.select($0) },
         available: @escaping @MainActor () -> [(id: String, name: String)] = { Keyboard.available }) {
        (self.defaults, self.current, self.select, self.available) = (defaults, current, select, available)
        id = defaults.string(forKey: Self.storeKey) ?? Self.none
        if defaults.string(forKey: Self.storeKey) == nil, let english = findEnglish() { id = english; defaults.set(english, forKey: Self.storeKey) }
        refresh()
        watch.onChange = { [weak self] in self?.refresh() }
    }

    /// 지금 키보드와 목록을 다시 읽는다. 달라진 것이 있을 때만 화면을 고친다.
    func refresh() {
        let now = current(), all = available()
        if active != now { active = now }
        if !list.elementsEqual(all, by: ==) { list = all }
    }

    /// 바꿀 수 있는 키보드가 둘 이상인지
    var canSwitch: Bool { list.count > 1 }
    var activeName: String { list.first { $0.id == active }?.name ?? "" }

    /// 검색창의 키보드 단추와 ⌘K: 시스템에 켜 둔 순서대로 다음 키보드로 바꾼다. 닫을 때는 처음 키보드로 되돌린다.
    func next() {
        refresh()
        let ids = list.map(\.id), now = active
        guard ids.count > 1 else { return }
        if before == nil { before = now }
        select(ids[((now.flatMap(ids.firstIndex(of:)) ?? -1) + 1) % ids.count])
        refresh()
    }

    func begin() {
        refresh()
        guard before == nil, id != Self.none else { return }
        before = current()
        if before != id { select(id) }
        refresh()
    }

    /// 큰 창에서 검색창으로 돌아올 때. 정한 키보드로 다시 바꾸되, 닫을 때 되돌릴 키보드는 처음 것을 그대로 둔다.
    func resume() {
        isHandedOver = false
        if before == nil { begin() } else if id != Self.none, current() != id { select(id) }
        refresh()
    }

    func end() {
        isHandedOver = false
        guard let old = before else { return }
        before = nil
        if current() != old { select(old) }
    }

    /// 설정과 메뉴에 보일 목록. 시스템에서 켜 둔 키보드를 그대로 따른다. 고른 뒤에 끈 키보드도 무엇을 골랐는지 알 수 있게 남긴다.
    var choices: [(id: String, name: String)] {
        let all = list, known = id == Self.none || all.contains { $0.id == id }
        return [(Self.none, loc("바꾸지 않음"))] + all + (known ? [] : [(id, id)])
    }
}

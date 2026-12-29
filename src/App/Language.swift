import Foundation

/// 화면 언어. 기본은 시스템 설정을 따르고, 바꾸면 앱을 다시 열지 않아도 적용된다.
enum Language: String, CaseIterable {
    case system, ko, en
    private static let storeKey = "language"

    static var current: Language {
        get { UserDefaults.standard.string(forKey: storeKey).flatMap(Language.init) ?? .system }
        set { if newValue == .system { UserDefaults.standard.removeObject(forKey: storeKey) } else { UserDefaults.standard.set(newValue.rawValue, forKey: storeKey) }; strings = load() }
    }

    /// 실제로 쓰는 언어 코드. 시스템 언어가 한국어도 영어도 아니면 영어로 보인다.
    static var code: String { current == .system ? (Bundle.main.preferredLocalizations.first ?? "ko") : current.rawValue }
    static var locale: Locale { current == .system ? .current : Locale(identifier: current.rawValue) }

    var name: String { switch self { case .system: loc("시스템 설정 따름"); case .ko: "한국어"; case .en: "English" } }

    fileprivate static var strings = load()
    private static func load() -> Bundle { Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main }
}

/// 화면에 보이는 글. 한국어 원문이 곧 찾는 키이고, 번역은 app/en.lproj/Localizable.strings에 둔다.
func loc(_ key: String, _ args: CVarArg...) -> String {
    let text = Language.strings.localizedString(forKey: key, value: key, table: nil)
    return args.isEmpty ? text : String(format: text, arguments: args)
}

/// 앱에 들어 있는 라이선스 파일
enum License {
    static func text(_ name: String) -> String { Bundle.main.url(forResource: name, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) }?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
}

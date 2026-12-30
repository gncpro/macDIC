import Foundation

/// 사전별 표시와 첫 화면에서 차지하는 비중. 여기 없는 사전도 기본 모양으로 쓸 수 있다.
struct Style {
    enum Badge { case koreanEnglish, american, british, synonyms, korean, japanese, french, other }
    let id: String, badge: Badge, weight: Int, isDefault: Bool
    static let known = [
        Style(id: "com.apple.dictionary.ko-en.NewAce", badge: .koreanEnglish, weight: 4, isDefault: true),
        Style(id: "com.apple.dictionary.NOAD", badge: .american, weight: 3, isDefault: true),
        Style(id: "com.apple.dictionary.ODE", badge: .british, weight: 3, isDefault: false),
        Style(id: "com.apple.dictionary.OAWT", badge: .synonyms, weight: 2, isDefault: true),
        Style(id: "com.apple.dictionary.OTE", badge: .synonyms, weight: 2, isDefault: false),
        Style(id: "com.apple.dictionary.ko.NewAce", badge: .korean, weight: 2, isDefault: false),
        Style(id: jaID, badge: .japanese, weight: 2, isDefault: false),
        Style(id: "com.apple.dictionary.ja.Daijirin", badge: .japanese, weight: 2, isDefault: false),
        Style(id: "com.apple.dictionary.OxfordFrench", badge: .french, weight: 2, isDefault: false),
        Style(id: "com.apple.dictionary.fr.Multi", badge: .french, weight: 2, isDefault: false),
    ]
    static func of(_ id: String) -> Style { known.first { $0.id == id } ?? Style(id: id, badge: .other, weight: 2, isDefault: false) }
}

/// 켜 둔 사전 ID 목록. 기기마다 내려받은 사전이 다르므로 동기화되지 않는 폴더에 저장한다.
struct Selection {
    private(set) var ids: Set<String>
    private let file: URL

    init(folder: URL) {
        file = folder.appendingPathComponent("dictionaries.json")
        let saved = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([String].self, from: $0) }
        ids = Set(saved ?? Style.known.filter(\.isDefault).map(\.id))
    }

    /// 켜 둔 사전 중 지금 쓸 수 있는 것. 사전 앱에서 체크를 껐다가 다시 켜면 여기서 정한 상태로 돌아온다. 잘 아는 사전을 먼저 둔다.
    func usable(in dicts: Dictionaries) -> [String] {
        let known = Style.known.map(\.id)
        return (known.filter(ids.contains) + ids.subtracting(known).sorted()).filter(dicts.isAvailable)
    }

    /// 처음 고를 사전: 기본 사전 가운데 내려받은 것. 하나도 없으면 내려받은 사전을 모두 켠다.
    mutating func chooseFirst(from downloaded: [String]) throws {
        let usual = Style.known.filter { $0.isDefault && downloaded.contains($0.id) }.map(\.id)
        ids = Set(usual.isEmpty ? downloaded : usual)
        if !ids.isEmpty { try save() }   // 빈 목록을 저장하면 나중에 사전을 내려받아도 꺼진 채로 남는다.
    }

    mutating func choose(_ new: Set<String>) throws {
        ids = new
        try save()
    }

    mutating func toggle(_ id: String) throws {
        ids.formSymmetricDifference([id])
        try save()
    }

    private func save() throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(ids.sorted()).write(to: file, options: .atomic)
    }
}

let koID = "com.apple.dictionary.ko-en.NewAce", korID = "com.apple.dictionary.ko.NewAce", jaID = "com.apple.dictionary.ja-en.WISDOM"
let noadID = "com.apple.dictionary.NOAD"
let englishIDs = [noadID, "com.apple.dictionary.ODE"]
let thesaurusIDs = ["com.apple.dictionary.OAWT", "com.apple.dictionary.OTE"]

func isHangul(_ s: String) -> Bool { s.range(of: #"\p{Hangul}"#, options: .regularExpression) != nil }
/// 한자나 가나로 쓴 말. 한국어 사전도 한자로 찾아지므로(約束 → 약속) 일본어 사전을 먼저 본다.
func isHanOrKana(_ s: String) -> Bool { !isHangul(s) && s.range(of: #"[\p{Han}\p{Hiragana}\p{Katakana}]"#, options: .regularExpression) != nil }
func inOrder(_ ids: [String], for word: String) -> [String] {
    guard isHanOrKana(word) else { return ids }
    let first = ids.filter { Style.of($0).badge == .japanese }
    return first + ids.filter { !first.contains($0) }
}
/// 가나로만 쓴 일본어. 소리가 같은 여러 단어가 함께 걸린다: はし → 橋, 箸, 端
func isKana(_ s: String) -> Bool { s.range(of: #"^[\p{Hiragana}\p{Katakana}ー]+$"#, options: .regularExpression) != nil }

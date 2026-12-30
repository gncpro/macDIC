import Foundation

/// 사전의 발음 기호를 미국 영어 음성이 읽는 국제 음성 기호로 바꾼다. 모르는 기호가 있으면 nil.
func spokenIPA(_ pron: String, respelling: Bool) -> String? {
    var s = pron.precomposedStringWithCanonicalMapping
    if let cut = s.firstIndex(where: { "/,;".contains($0) }) { s = String(s[..<cut]) }
    s = s.filter { !"()-‐ ".contains($0) }.replacingOccurrences(of: "ε", with: "ɛ").replacingOccurrences(of: "g", with: "ɡ")
    guard !s.isEmpty else { return nil }
    return (respelling ? respelled(s) : jones(s)).map(readable)
}

/// 소리 낼 말. ipa가 없으면 음성이 글자를 보고 읽는다.
struct Spoken: Codable, Equatable { let text: String; var ipa: String? = nil }

extension Dictionaries {
    /// 한 단어의 발음이 둘 이상일 때(lead, record) 그 발음들. 하나뿐이면 글자 그대로 읽는 편이 자연스러우므로 비운다.
    func readings(_ id: String, _ word: String) -> [(pron: String, ipa: String)] {
        guard id == koID || id == noadID, !functionWords.contains(word) else { return [] }
        var seen = Set<String>(), out: [(pron: String, ipa: String)] = []
        for e in entries(id, word, findPhrase: false) where e.title == word {
            for pron in e.senses.map({ $0.sound.isEmpty ? e.pron : $0.sound }) {
                // but의 bət과 bʌt처럼 강약만 다른 것은 같은 발음으로 본다.
                guard let ipa = spokenIPA(pron, respelling: id == noadID), seen.insert(ipa.replacingOccurrences(of: "ˌ", with: "").replacingOccurrences(of: "ʌ", with: "ə")).inserted else { continue }
                out.append((pron, ipa))
            }
        }
        return out.count > 1 ? out : []
    }

    /// 사전의 한 줄을 소리 낼 때. word는 읽을 말, sound는 그 줄의 발음
    func spoken(_ word: String, _ id: String?, sound: String, pos: String) -> Spoken {
        // 유의어 사전에는 발음이 없으므로 미국 사전에서 같은 품사의 발음을 찾는다.
        if let id, id != koID, sound.isEmpty, !pos.isEmpty, isAvailable(noadID), !readings(noadID, word).isEmpty {
            let same = entries(noadID, word, findPhrase: false).filter { $0.title == word }.flatMap { e in e.senses.filter { $0.pos == pos }.map { $0.sound.isEmpty ? e.pron : $0.sound } }
            return Spoken(text: word, ipa: Set(same).count == 1 ? spokenIPA(same[0], respelling: true) : nil)
        }
        guard let id, !readings(id, word).isEmpty else { return Spoken(text: word) }
        return Spoken(text: word, ipa: spokenIPA(sound, respelling: id == noadID))
    }
}

/// 읽어 줄 수 있는 언어. 음성마다 메모리를 따로 쓰므로 한 번에 하나만 고른다. 값은 macOS 음성의 언어 코드이다.
enum Tongue: String, CaseIterable, Codable {
    case en = "en-US", ko = "ko-KR", ja = "ja-JP", fr = "fr-FR"

    /// 어느 언어의 말인지. 영어와 글자가 같은 프랑스어는 사전이나 고른 목록으로 구별한다.
    static func of(_ word: String, source: String? = nil, language: Foreign? = nil) -> Tongue? {
        if isHangul(word) { return .ko }
        if isHanOrKana(word) { return .ja }
        guard word.contains(where: \.isLetter) else { return nil }
        return language == .fr || source.map(Foreign.fr.dictionaries.contains) == true ? .fr : .en
    }
}

/// macOS 음성마다 못 읽는 기호가 있어 모두 읽을 수 있는 것으로 고친다: ɹ → r, 강세 있는 ɝ → ɜr, 약한 ɚ → ər.
/// 모음 사이의 약한 t는 미국 발음대로 ɾ(water), 끝의 tən은 tn(button)으로 읽힌다.
private func readable(_ s: String) -> String {
    let v = "iɪuʊeɛæɑɔoaʌəɝ"
    return [("ɚ", "əɹ"), ("ɪɹ", "iɹ"), ("(?<=[\(v)ɹ])t(?=[əiɪoʌu])(?!ən)", "ɾ"), ("(?<=[\(v)])tən(?![\(v)])", "tn"), ("ɹ", "r"), ("ɝ", "ɜr")]
        .reduce(s) { $0.replacingOccurrences(of: $1.0, with: $1.1, options: .regularExpression) }
}

private let vowels: Set<String> = ["i", "ɪ", "u", "ʊ", "eɪ", "ɛ", "æ", "ɑ", "ɔ", "oʊ", "aɪ", "aʊ", "ɔɪ", "ʌ", "ə", "ɝ", "ɚ"]

private func tokens(_ s: String, _ table: [(String, String)]) -> [String]? {
    var rest = Substring(s), out: [String] = []
    while !rest.isEmpty {
        guard let (k, v) = table.first(where: { rest.unicodeScalars.starts(with: $0.0.unicodeScalars) }) else { return nil }
        rest = Substring(rest.unicodeScalars.dropFirst(k.unicodeScalars.count)); if !v.isEmpty { out.append(v) }
    }
    return out
}

/// 미국 사전(NOAD)의 철자식 표기: ˈTHərəlē
private func respelled(_ s: String) -> String? {
    let table = [("o͞o", "u"), ("o͝o", "ʊ"), ("T͟H", "ð"), ("TH", "θ"), ("SH", "ʃ"), ("ZH", "ʒ"), ("CH", "tʃ"), ("NG", "ŋ"), ("KH", "k"), ("hw", "w"), ("ou", "aʊ"), ("oi", "ɔɪ"),
                 ("ər", "ɚ"), ("ā", "eɪ"), ("ē", "i"), ("ī", "aɪ"), ("ō", "oʊ"), ("ä", "ɑ"), ("ô", "ɔ"), ("a", "æ"), ("e", "ɛ"), ("i", "ɪ"), ("ə", "ə"), ("j", "dʒ"), ("y", "j"), ("r", "ɹ")]
        + "ˈˌbdfɡhklmnpstvwz".map { (String($0), String($0)) }
    guard var t = tokens(s.precomposedStringWithCanonicalMapping, table) else { return nil }
    if t.filter(vowels.contains).count == 1, !t.contains("ˈ") { t.insert("ˈ", at: 0) }
    var stressed = false
    for i in t.indices {
        if t[i] == "ˈ" || t[i] == "ˌ" { stressed = true } else if vowels.contains(t[i]) {
            if stressed { t[i] = ["ə": "ʌ", "ɚ": "ɝ"][t[i]] ?? t[i] }
            stressed = false
        }
    }
    return t.contains(where: vowels.contains) ? t.joined() : nil
}

/// 한영사전의 표기: 모음 위의 ´는 제1 강세, `는 제2 강세 (hʌ́mbl)
private func jones(_ s: String) -> String? {
    // 강세를 모음 앞의 표시로 옮긴 뒤 소리로 나눈다.
    var plain = "", marks = Array(s.decomposedStringWithCanonicalMapping.unicodeScalars), i = 0
    while i < marks.count {
        if marks[i].value == 0x2D0, i == 0 || !"aeiouəɛɔɑæʌ\u{301}\u{300}".unicodeScalars.contains(marks[i - 1]) { i += 1 }   // 자음 뒤의 ː는 사전의 오타이다 (wound wuːndː).
        else if i + 1 < marks.count, marks[i + 1].value == 0x301 || marks[i + 1].value == 0x300 { plain += marks[i + 1].value == 0x301 ? "ˈ" : "ˌ"; plain.unicodeScalars.append(marks[i]); i += 2 }
        else { plain.unicodeScalars.append(marks[i]); i += 1 }
    }
    marks = []
    let table = [("tʃ", "tʃ"), ("ʧ", "tʃ"), ("dʒ", "dʒ"), ("ʤ", "dʒ"), ("əːr", "ɝ"), ("əː", "ɝ"), ("ɔːi", "ɔɪ"), ("ɔi", "ɔɪ"), ("ei", "eɪ"), ("ai", "aɪ"), ("au", "aʊ"), ("ou", "oʊ"),
                 ("iər", "ɪɹ"), ("uər", "ʊɹ"), ("ɛər", "ɛɹ"), ("eər", "ɛɹ"), ("iː", "i"), ("uː", "u"), ("ɔː", "ɔ"), ("ɑː", "ɑ"), ("aː", "ɑ"), ("i", "ɪ"), ("u", "ʊ"), ("e", "ɛ"), ("ɛ", "ɛ"), ("ɔ", "ɔ"), ("ɑ", "ɑ"), ("a", "ɑ"),
                 ("æ", "æ"), ("ʌ", "ʌ"), ("ə", "ə"), ("o", "oʊ"), ("r", "ɹ"), ("j", "j")] + "ˈˌbdfɡhklmnpstvwzŋθðʃʒ".map { (String($0), String($0)) }
    guard let raw = tokens(plain, table) else { return nil }
    var t = raw.flatMap { ["ɪɹ", "ʊɹ", "ɛɹ"].contains($0) ? [String($0.first!), "ɹ"] : [$0] }
    func isVowel(_ k: Int) -> Bool { t.indices.contains(k) && vowels.contains(t[k]) }
    func startsVowel(_ k: Int) -> Bool { isVowel(k) || (t.indices.contains(k) && "ˈˌ".contains(t[k]) && isVowel(k + 1)) }
    // ər는 뒤에 모음이 없을 때만 한 소리이고, 끝의 l·m·n은 앞에 ə가 있는 것처럼 읽는다. 약한 i는 끝이나 모음 앞에서 i이다.
    var k = 0
    while k < t.count {
        if t[k] == "ə", k + 1 < t.count, t[k + 1] == "ɹ", !startsVowel(k + 2) { t[k] = "ɚ"; t.remove(at: k + 1) }
        else if ["l", "m", "n"].contains(t[k]), k > 0, !isVowel(k - 1), !["ˈ", "ˌ", "ɹ", "l"].contains(t[k - 1]), !startsVowel(k + 1), t.prefix(k).contains(where: vowels.contains), t.indices.contains(k + 1) ? t[k + 1] != "j" : true { t.insert("ə", at: k); k += 1 }
        else if t[k] == "ɪ", k == t.count - 1 || startsVowel(k + 1), k == 0 || !"ˈˌ".contains(t[k - 1]) { t[k] = "i" }
        else if t[k] == "ʊ", startsVowel(k + 1) { t[k] = "u" }
        k += 1
    }
    // 강세 표시는 음절이 시작되는 자음 앞에 둔다.
    let onsets: Set<String> = Set("p b t d k ɡ f v θ ð s z ʃ ʒ h m n l ɹ w j tʃ dʒ pl pɹ bl bɹ tɹ tw dɹ dw kl kɹ kw ɡl ɡɹ ɡw fl fɹ θɹ θw ʃɹ sp st sk sf sm sn sl sw spl spɹ stɹ skɹ skw pj bj kj fj vj hj mj".split(separator: " ").map(String.init))
    k = 0
    while k < t.count {
        if "ˈˌ".contains(t[k]) {
            var j = k
            while j > 0, !vowels.contains(t[j - 1]), !"ˈˌ".contains(t[j - 1]), onsets.contains(t[(j - 1)..<k].joined()) { j -= 1 }
            if !t[..<j].contains(where: vowels.contains) { j = t[..<j].lastIndex { "ˈˌ".contains($0) }.map { $0 + 1 } ?? 0 }
            let m = t.remove(at: k); t.insert(m, at: j)
        }
        k += 1
    }
    let count = t.filter(vowels.contains).count
    if count == 1, !t.contains("ˈ") { t.insert("ˈ", at: 0) }
    if count == 0 { return nil }
    return t.joined()
}

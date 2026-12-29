import Foundation

/// 한국어로 찾을 때 영어를 거쳐 함께 볼 수 있는 언어. 실제 사전으로 정확도를 확인한 언어만 넣는다.
enum Foreign: String, CaseIterable, Codable {
    case ja, fr
    /// 영어와 짝을 이룬 사전
    var id: String { dictionaries[0] }
    /// 이 언어의 사전들. 맨 앞이 영어와 짝을 이룬 것이다.
    var dictionaries: [String] { switch self { case .ja: [jaID, "com.apple.dictionary.ja.Daijirin"]; case .fr: ["com.apple.dictionary.OxfordFrench", "com.apple.dictionary.fr.Multi"] } }
    /// 영어와 글자가 같은 언어. 철자가 같은 영어 단어(pain, manger)와 헷갈리므로, 어느 언어에서 고른 말인지 기억해야 한다.
    var isLatin: Bool { self != .ja }

    /// 사전에서 찾을 모양. 프랑스어 대명동사는 원래 동사 항목에 들어 있다: se marier → marier
    func headword(_ word: String) -> String {
        self == .fr ? word.replacingOccurrences(of: #"^(se |s['’])"#, with: "", options: .regularExpression) : word
    }
}

/// 우리말에 대응하는 다른 언어의 단어 하나. reading은 일본어의 가나 표기나 프랑스어 명사의 성, through는 거쳐 온 영어 단어들이다.
struct ForeignWord { let word: String, reading: String, through: [String], meaning: String }

/// macOS에는 한일사전이나 한불사전이 없어 영어를 거쳐 찾는다: 겸손 → modesty, humility → 謙遜
/// 영어가 여러 뜻이면 엉뚱한 말이 섞이므로, 찾은 말을 다시 영어로 찾아 같은 영어 단어가 나오는 것만 남긴다.
func foreignWords(_ language: Foreign, of query: String, from found: [Translation], in dicts: Dictionaries, max: Int = 6, onlySure: Bool = true) -> [ForeignWord] {
    guard dicts.isAvailable(language.id) else { return [] }
    let sure = found.filter(\.exact) + found.filter { $0.confirmed && !$0.exact }, isSure = onlySure && !sure.isEmpty, pivots = Array(isSure ? sure.prefix(8) : found.prefix(6))
    // 앞에 나온 영어 단어일수록 원래 뜻에 가깝다.
    var weight: [String: Double] = [:]
    for (i, t) in found.prefix(16).enumerated() { for w in [key(t.candidate.word), singular(key(t.candidate.word))] where weight[w] == nil { weight[w] = 1 / Double(i + 1) } }
    let isVerb = query.hasSuffix("다") && query.count > 1 && found.first?.candidate.isNoun != true   // 바다(the sea)는 용언이 아니다.
    struct Hit { let word: String, gender: String, entry: Entry, english: [String], score: Double, isSame: Bool, fits: Bool }
    var hits = [[Hit]](repeating: [], count: pivots.count)
    let write = NSLock()
    DispatchQueue.concurrentPerform(iterations: pivots.count) { p in
        let c = pivots[p].candidate
        func entries(_ word: String) -> [Entry] { dicts.pages(language.id, word).filter { key($0.title) == word && (language == .ja || $0.isFromEnglish) } }
        // 부모 → parents처럼 여럿을 뜻하는 말은 하나일 때의 항목에 있다.
        var english = key(c.word), from = entries(english)
        if from.isEmpty, p < 3, singular(english) != english { english = singular(english); from = entries(english) }
        let words = from.flatMap { language == .ja ? $0.japanese(verb: isVerb).map { ($0.word, "", $0.isCore, $0.fits) } : $0.european(verb: isVerb) } as [(word: String, gender: String, isCore: Bool, fits: Bool)]
        var mine: [Hit] = [], seen = Set<String>()
        for (rank, w) in (words.filter(\.fits) + words.filter { !$0.fits }).prefix(20).enumerated() {
            guard let e = language == .ja ? dicts.japanese(w.word, meaning: english) : dicts.european(w.word, language, meaning: english) else { continue }
            let title = language == .ja || language.headword(w.word) == w.word ? e.title : w.word
            guard seen.insert(title).inserted else { continue }
            let back = (language == .ja ? e.englishWords : e.mainEnglish).filter { weight[$0] != nil }
            // 한자가 같은 말(約束)과 사전에서 핵심 뜻으로 표시한 말에 점수를 더한다.
            let isSame = !c.hanja.isEmpty && simplified(stem(e.title)) == simplified(c.hanja)
            // 유럽어 사전은 가장 알맞은 말을 맨 앞에 둔다: eat → manger, prendre
            let first = language == .ja || !w.fits ? 0 : 1 / Double(rank + 1)
            mine.append(Hit(word: title, gender: isVerb ? "" : w.gender.isEmpty && w.fits ? e.gender : w.gender, entry: e, english: back, score: back.reduce(0) { $0 + weight[$1]! } + (isSame ? 2 : 0) + (w.isCore ? 0.6 : 0) + first, isSame: isSame, fits: w.fits))
        }
        mine = mine.enumerated().sorted { ($1.element.score, $0.offset) < ($0.element.score, $1.offset) }.map(\.element)
        write.withLock { hits[p] = mine }
    }
    // 품사가 다른 말은 영어 단어 둘 이상이 가리킬 때만 쓴다. 항상 → always처럼 명사도 용언도 아닌 말은 품사를 따지지 않는다.
    if hits.joined().contains(where: \.fits) { hits = hits.map { $0.filter { $0.fits || $0.english.count > 1 } } }
    // 소리만 같은 말(다리: 足, 橋)이 고루 보이게 영어 단어마다 하나씩 먼저 고르고, 다음부터는 영어 단어 둘 이상이 가리키는 말만 더한다.
    var out: [Hit] = [], used = Set<String>()
    func take(_ list: [Hit], upTo limit: Int) { for h in list where out.count < limit && used.insert(stem(h.word)).inserted { out.append(h) } }
    let near = hits.prefix(4), all = hits.flatMap { $0 }.sorted { $0.score > $1.score }
    take(all.filter(\.isSame), upTo: max)
    take(near.compactMap(\.first), upTo: max)
    take(all.filter { $0.english.count > 1 }, upTo: max)
    take(near.flatMap { $0 }, upTo: min(max, 3))
    // 신발 → footwear처럼 확실한 단어로 찾지 못했으면 나머지 후보(shoes)로 한 번 더 찾는다.
    if out.isEmpty, isSure { return foreignWords(language, of: query, from: found, in: dicts, max: max, onlySure: false) }
    return out.sorted { $0.score > $1.score }.map {
        ForeignWord(word: $0.word, reading: language == .ja ? dicts.reading($0.entry) : $0.gender, through: $0.english, meaning: $0.entry.senses.first?.meaning ?? "")
    }
}

private func singular(_ s: String) -> String { s.count > 3 && s.hasSuffix("s") && !s.hasSuffix("ss") ? String(s.dropLast()) : s }
/// 學校와 学校처럼 모양만 다른 한자를 맞춰 본다.
private func simplified(_ s: String) -> String { s.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? s }
private let endings = ["している", "する", "した", "な", "に", "の", "だ", "さ"]
private func stem(_ word: String) -> String { endings.first { word.hasSuffix($0) && word.count > $0.count }.map { String(word.dropLast($0.count)) } ?? word }

extension Dictionaries {
    /// 다른 언어의 목록에서 고른 말은 영어 쪽 항목을 빼고 찾는다.
    func entries(_ id: String, _ word: String, in language: Foreign?) -> [Entry] {
        guard let language, language.isLatin else { return entries(id, word) }
        return entries(id, language.headword(word), findPhrase: false).filter { !$0.isFromEnglish }
    }

    /// 영어 뜻을 가진 표제어. 영어 쪽 항목(pain = 고통)은 빼고 그 언어의 항목(pain = 빵)만 본다.
    func european(_ word: String, _ language: Foreign, meaning: String) -> Entry? {
        let name = language.headword(word)
        return pages(language.id, name).first { !$0.isFromEnglish && $0.title.compare(name, options: .caseInsensitive) == .orderedSame && $0.mainEnglish.contains(meaning) }
    }

    /// 뜻풀이에 쓰인 모양(謙遜した, 愛している, リンゴ)에서, 그 영어 뜻을 가진 표제어를 찾는다.
    func japanese(_ word: String, meaning: String) -> Entry? {
        var forms = [word, stem(word)]
        if let kana = word.applyingTransform(.hiraganaToKatakana, reverse: true), kana != word { forms.append(kana) }
        for form in forms {
            let found = pages(jaID, form).flatMap { [$0] + $0.derived }.filter { $0.isJapanese && $0.title != "為る" && !$0.title.contains(where: { "―～！()（）".contains($0) }) }
            if let e = (found.filter { $0.title == form } + found.filter { $0.title != form && !$0.id.contains("#") }).first(where: { $0.englishWords.contains(meaning) }) { return e }
        }
        return nil
    }

    /// 가나 표기. 静かな처럼 본문 안에 따로 풀이한 말은 표제어(静か)의 것을 빌린다.
    func reading(_ e: Entry) -> String {
        let base = stem(e.title)
        guard e.reading.isEmpty, base != e.title, let from = pages(jaID, base).first(where: { $0.derived.contains { $0.title == e.title } }), !from.reading.isEmpty else { return e.reading }
        return from.reading + e.title.dropFirst(base.count)
    }
}

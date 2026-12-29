import Foundation

/// 우리말에 대응하는 영어 단어 하나. confirmed는 영한사전에서 거꾸로 찾아도 같은 우리말이 나온다는 뜻이다. language는 영어가 아닌 후보의 언어.
struct Translation { let candidate: Candidate, korean: String, definition: Sense?, confirmed: Bool, exact: Bool; var language: Foreign? = nil }

/// 영어 후보 단어 목록. 영한사전에서 거꾸로 찾아도 같은 우리말이 나오는 단어를 앞에 두고,
/// 소리만 같은 말(배: 복부·선박·과일)이 여럿이면 번갈아 놓아 첫 화면에 고루 보이게 한다.
func translations(of query: String, in dicts: Dictionaries, english: String?) -> [Translation] {
    let entries = dicts.entries(koID, query)
    let same = entries.filter { key($0.title) == key(query) }
    var list: [(home: Int, c: Candidate)] = [], homes = same.isEmpty ? entries : same, names = [Substring(query)]
    // 창문 ☞ 창, 항상 ＝ 늘: 풀이가 없으면 가리키는 항목의 것을 쓴다.
    if homes.allSatisfy(\.candidates.isEmpty) {
        let links = homes.compactMap(\.reference)
        homes = links.flatMap { l in let to = dicts.entries(koID, l.title), exact = to.filter { $0.id == l.id }; return exact.isEmpty ? Array(to.prefix(1)) : exact }
        names += links.map { Substring($0.title) }
    }
    for (home, e) in homes.enumerated() {
        for c in e.candidates {
            if let i = list.firstIndex(where: { $0.c.word.lowercased() == c.word.lowercased() }) {
                if !c.label.isEmpty, !list[i].c.label.contains(c.label) { list[i].c.label += " " + c.label }
            } else if list.count < 40, list.filter({ $0.home == home }).count < 16 { list.append((home, c)) }
        }
    }
    guard !list.isEmpty else { return [] }
    let isVerb = query.hasSuffix("다") && query.count > 1
    // 활용형까지 맞춘다: 예쁘다 → 예쁜, 어렵다 → 어려운(ㅂ 불규칙). 자모로 풀어 앞부분을 비교한다.
    func jamo(_ s: String) -> [Unicode.Scalar] { Array(s.decomposedStringWithCanonicalMapping.unicodeScalars) }
    var stem = jamo(isVerb ? String(query.dropLast()) : query)
    if isVerb, stem.last == "\u{11B8}" { stem.removeLast() }
    func inflects(_ t: Substring) -> Bool { query.count > (isVerb ? 2 : 1) && (isVerb ? jamo(String(t)).starts(with: stem) : t.hasPrefix(query)) }

    var rows = [Translation?](repeating: nil, count: list.count)
    let write = NSLock()
    DispatchQueue.concurrentPerform(iterations: list.count) { i in
        let c = list[i].c
        let back = dicts.entries(koID, c.word, findPhrase: false).flatMap(\.senses).map { plain($0.meaning) }.filter { !$0.isEmpty }
        func tokens(_ s: String) -> [Substring] { s.split { !$0.isLetter } }
        let exact = back.first { !names.filter(tokens($0).contains).isEmpty }
        let match = exact ?? back.first { tokens($0).contains(where: inflects) }
        let ko = match ?? back.first ?? ""
        // 명사로 쓰인 대역어에는 명사 뜻을, 용언에는 동사·형용사 뜻을 붙인다.
        let defs = english.map { dicts.entries($0, c.word, findPhrase: false).flatMap(\.senses) } ?? []
        let def = (c.isNoun ? defs.first { $0.pos.contains("noun") && !$0.pos.contains("pronoun") } : isVerb ? defs.first { $0.pos.contains("verb") && !$0.pos.contains("adverb") || $0.pos.contains("adjective") } : nil) ?? defs.first
        write.withLock { rows[i] = Translation(candidate: c, korean: ko, definition: def, confirmed: match != nil, exact: exact != nil) }
    }
    /// 소리만 같은 말을 번갈아 놓는다.
    func alternate(_ picked: [Int]) -> [Int] {
        var turn: [Int: Int] = [:]
        return picked.map { i -> (Int, Int) in turn[list[i].home, default: 0] += 1; return (turn[list[i].home]!, i) }.sorted { $0 < $1 }.map(\.1)
    }
    // 똑같은 말이 나오는 단어를 먼저 둔다. 앞부분만 같은 것(가르다 → 가르마)은 뒤로 보낸다.
    let confirmed = alternate(list.indices.filter { rows[$0]!.exact }) + alternate(list.indices.filter { rows[$0]!.confirmed && !rows[$0]!.exact })
    return (confirmed + list.indices.filter { !rows[$0]!.confirmed }).map { rows[$0]! }
}

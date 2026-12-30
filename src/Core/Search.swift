import Foundation

/// 검색 결과 한 줄
struct Row: Identifiable {
    enum Kind { case sense, korean, suggested, single, guess, back, ai, related }   // 뜻, 한→영 후보, 추천 단어, 낱말로 찾기, 철자 추천, 돌아가기, AI 추천, 어미를 뗀 말의 후보
    let id = UUID()
    let kind: Kind, word: String      // word: 다시 찾거나 자동완성할 단어
    var source: String? = nil         // 사전 ID
    var title = "", detail = "", copy = ""
    var saving: (meaning: String, example: String)? = nil
    var compare: [String] = []
    var more: [String] = []           // 펼쳤을 때 보여 줄 예문, 어법, 사전 이름
    var language: Foreign? = nil      // 영어가 아닌 언어의 목록에서 나온 말
    var sound = "", pos = ""          // 이 뜻의 발음 기호와 품사

    func with(_ kind: Kind) -> Row { Row(kind: kind, word: word, source: source, title: title, detail: detail, copy: copy, saving: saving, compare: compare, more: more, language: language, sound: sound, pos: pos) }

    /// 고른 언어로 읽어 줄 말. 활용형을 찾았으면 사전의 원형(word)이 아니라 찾은 그대로(words) 읽는다. 그 언어가 아니면 nil
    func toSay(_ query: String, in tongue: Tongue) -> String? {
        func isSame(_ s: String) -> Bool { Tongue.of(s, source: source, language: language) == tongue }
        guard kind != .back, isSame(word) else { return nil }
        return kind == .sense && isSame(query) && wordsToCompare(query).count == 1 ? query : word
    }
}

/// 어떤 결과를 어떤 순서로 보여 줄지 정한다.
struct Search {
    static let page = 9
    let dicts: Dictionaries, sources: [String]
    private var english: String? { englishIDs.first(where: sources.contains) }

    /// 철자 추천을 뺀 모든 결과. back은 방금 본 한→영 목록, language는 그 목록에서 고른 말의 언어이다.
    func rows(_ query: String, back: (query: String, words: [String])? = nil, in language: Foreign? = nil) -> [Row] {
        if let language, language.isLatin, case let found = sources.filter(language.dictionaries.contains).flatMap({ senses($0, query, in: language) }), !found.isEmpty {
            return found.prefix(Self.page - 1) + (back.map { [Row(kind: .back, word: $0.query)] } ?? [])
        }
        let compared = wordsToCompare(query)
        if compared.count > 1, case let found = comparison(compared), !found.isEmpty { return found }
        if isHangul(query), sources.contains(koID), case let found = korean(query), !found.isEmpty {
            return found + sources.filter { $0 != koID }.flatMap { senses($0, query).prefix(4) }
        }
        return lookup(query, back)
    }

    func senses(_ id: String, _ query: String, label: Bool = false, in language: Foreign? = nil) -> [Row] {
        dicts.entries(id, query, in: language).flatMap { e in
            e.senses.map { s in
                let sound = s.sound.isEmpty ? e.pron : s.sound, head = e.title + (sound.isEmpty ? "" : " |\(sound)|")
                let title = (label ? "\(query)  —  " : "") + (s.pos.isEmpty ? "" : "[\(s.pos)] ") + s.meaning
                return Row(kind: .sense, word: e.title, source: id, title: title, detail: head + (s.example.isEmpty ? "" : "   \(s.example)"),
                           copy: s.meaning, saving: (title, s.example), compare: [e.title],
                           more: (s.examples.isEmpty ? [s.example] : Array(s.examples.prefix(6))) + [s.note, dicts.name(id)], language: language, sound: sound, pos: s.pos)
            }
        }
    }

    /// 여러 단어의 뜻을 번갈아 보여 준다.
    private func comparison(_ words: [String]) -> [Row] {
        let main = [koID, english].compactMap { $0 }.filter(sources.contains)
        return main.indices.flatMap { d in words.flatMap { senses(main[d], $0, label: true).prefix(max(1, (d == 0 ? 5 : 4) / words.count)) } }
    }

    /// 영어 후보 단어마다 한 줄
    private func korean(_ query: String) -> [Row] {
        let found = translations(of: query, in: dicts, english: english)
        let best = (found.filter(\.confirmed) + found.filter { !$0.confirmed }).map(\.candidate.word)
        return found.map { t in
            let c = t.candidate
            let en = t.definition.map { ($0.pos.isEmpty ? "" : "[\($0.pos)] ") + $0.meaning } ?? ""
            let origin = [c.hanja, c.label].filter { !$0.isEmpty }.joined(separator: " ")
            let title = c.word + (t.korean.isEmpty ? "" : "  —  " + t.korean)
            return Row(kind: .korean, word: c.word, source: koID, title: title, detail: [origin, en].filter { !$0.isEmpty }.joined(separator: "   ·   "), copy: c.word,
                       saving: ([t.korean, en].filter { !$0.isEmpty }.joined(separator: "\n"), c.examples.first ?? ""), compare: [c.word] + best.filter { $0 != c.word }.prefix(2))
        }
    }

    /// 우리말에 맞는 다른 언어의 후보. 영어 목록보다 오래 걸리므로 따로 찾아 뒤에 더한다.
    func foreign(_ query: String, _ languages: [Foreign], note: (String) -> String) -> [Row] {
        guard isHangul(query), wordsToCompare(query).count == 1, sources.contains(koID), case let languages = languages.filter({ sources.contains($0.id) }), !languages.isEmpty else { return [] }
        let english = translations(of: query, in: dicts, english: nil)
        return languages.flatMap { l in
            let found = foreignWords(l, of: query, from: english, in: dicts, max: languages.count > 1 ? 3 : 6), words = found.map(\.word)
            return found.map { f in
                let through = f.through.prefix(4).joined(separator: ", ")
                return Row(kind: .korean, word: f.word, source: l.id, title: f.word + (f.reading.isEmpty ? "" : " (\(f.reading))"), detail: note(through), copy: f.word,
                           saving: ([f.reading, "\(query) (\(through))"].filter { !$0.isEmpty }.joined(separator: "\n"), ""), compare: [f.word] + words.filter { $0 != f.word }.prefix(2), language: l)
            }
        }
    }

    /// AI에 함께 알려 줄 국어사전의 풀이와 예문. 소리만 같은 말이 여럿이면 어느 뜻인지 알 수 없으므로 주지 않는다.
    func context(of query: String) -> (meaning: String, example: String) {
        let same = dicts.isAvailable(korID) ? dicts.entries(korID, query).filter { key($0.title) == key(query) } : []
        guard same.count == 1, let s = same[0].senses.first else { return ("", "") }
        return (plain(s.meaning), s.example)
    }

    /// AI가 낸 말을 사전으로 확인한 줄. 사전에 있는 단어를 앞에 두고, 어느 사전에도 없는 낱말은 지어낸 것일 수 있어 뺀다.
    func suggestions(_ words: [String], for query: String, phrase note: String) -> [Row] {
        var seen = Set<String>(), checked: [Row] = [], phrases: [Row] = []
        for w in words.map({ $0.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)) }) {
            let n = w.split(separator: " ").count
            guard (1...5).contains(n), !isHangul(w), w.range(of: "[A-Za-z]", options: .regularExpression) != nil, seen.insert(w.lowercased()).inserted else { continue }
            // 뿌듯하다 → content: 명사 「내용」이 아니라 형용사 「만족한」의 뜻을 보인다.
            let senses = sources.contains(koID) ? dicts.entries(koID, w, findPhrase: false).flatMap(\.senses) : [], fit = senses.filter { $0.pos.contains("형용사") || $0.pos.contains("동사") }
            let ko = (query.hasSuffix("다") && !fit.isEmpty ? fit : senses).map { plain($0.meaning) }.filter { !$0.isEmpty }
            let en = english.flatMap { dicts.entries($0, w, findPhrase: false).flatMap(\.senses).first }.map { ($0.pos.isEmpty ? "" : "[\($0.pos)] ") + $0.meaning } ?? ""
            let meaning = ko.first { $0.contains(query) } ?? ko.first ?? "", isKnown = !meaning.isEmpty || !en.isEmpty
            guard isKnown || n > 1 else { continue }
            let row = Row(kind: .ai, word: w, title: w + (meaning.isEmpty ? "" : "  —  " + meaning), detail: isKnown ? en : note, copy: w, saving: ([meaning, en].filter { !$0.isEmpty }.joined(separator: "\n"), ""))
            if isKnown { checked.append(row) } else { phrases.append(row) }
        }
        var rows = Array((checked + phrases).prefix(6))
        let all = rows.map(\.word)
        for i in rows.indices { rows[i].compare = [all[i]] + all.filter { $0 != all[i] }.prefix(2) }
        return rows
    }

    /// AI를 쓸 수 없을 때: 완성도 → 완성처럼 뒤에 붙은 말을 떼고 찾는다. 「화」는 고도화 → 고도처럼 뜻이 달라져 떼지 않는다.
    func related(_ query: String, note: (String) -> String) -> [Row] {
        guard query.count > 2, sources.contains(koID), let last = query.last, "도성감력률율".contains(last) else { return [] }
        let base = String(query.dropLast())
        return korean(base).prefix(5).map { r in
            var r = r.with(.related)
            r.detail = [note(base), r.detail].filter { !$0.isEmpty }.joined(separator: "   ·   ")
            return r
        }
    }

    private func lookup(_ query: String, _ back: (query: String, words: [String])?) -> [Row] {
        // 결과가 있는 사전마다 한 줄씩 먼저 주고, 첫 화면의 남은 줄은 비중에 따라 나눈다.
        let sources = inOrder(sources, for: query), found = sources.map { senses($0, query) }
        var take = found.map { min($0.count, 1) }
        while take.reduce(0, +) < Self.page {
            let open = found.indices.filter { take[$0] < found[$0].count }
            guard let next = open.max(by: { a, b in
                let (x, y) = (Style.of(sources[a]).weight * (take[b] + 1), Style.of(sources[b]).weight * (take[a] + 1))
                return x == y ? a > b : x < y
            }) else { break }
            take[next] += 1
        }
        var rows = zip(found, take).flatMap { Array($0.prefix($1)) }
        // 방금 한→영 목록에서 고른 단어이면 첫 화면 끝에 돌아가는 줄을 둔다.
        if !rows.isEmpty, let back, back.words.contains(query.lowercased()) { rows.insert(Row(kind: .back, word: back.query), at: min(rows.count, Self.page - 1)) }

        // 추천 단어는 표제어가 깔끔한 영영사전에서 먼저 찾는다.
        var seen = Set([query.lowercased()] + rows.map { $0.word.lowercased() })
        var words: [String] = []
        for id in englishIDs.filter(sources.contains) + sources.filter({ !englishIDs.contains($0) }) where words.isEmpty {
            // 한영 표제어 "학교 (學校)"는 한자를 떼고 쓴다.
            for w in dicts.headwords(id, prefix: query, max: 60).map({ $0.replacingOccurrences(of: #" \([^)]*\)$"#, with: "", options: .regularExpression) }) where words.count < (rows.isEmpty ? Self.page : 5) {
                if !w.contains("—"), w.lowercased().hasPrefix(query.lowercased()), seen.insert(w.lowercased()).inserted { words.append(w) }
            }
        }
        // 뜻이 이미 나온 화면에서는 입력 속도를 위해 색인에 있는 추천 단어에만 뜻을 붙인다.
        return rows + words.map { suggestion($0, .suggested, findPhrase: rows.isEmpty) }
    }

    /// 결과가 없을 때 보여 줄 단어. 철자가 맞는데 사전에 없는 표현이면 낱말별로 찾아볼 수 있게 한다.
    func fallback(_ query: String, guesses: [String], misspelled: Bool) -> [Row] {
        if query.contains(" "), !misspelled {
            return key(query).split(separator: " ").map(String.init).filter { !functionWords.contains($0) }.map { suggestion($0, .single) }
        }
        return guesses.prefix(Self.page).map { suggestion($0, .guess) }
    }

    private func suggestion(_ w: String, _ kind: Row.Kind, findPhrase: Bool = true) -> Row {
        Row(kind: kind, word: w, title: w, detail: sources.first.flatMap { dicts.entries($0, w, findPhrase: findPhrase).first?.senses.first?.meaning } ?? "", compare: [w])
    }
}

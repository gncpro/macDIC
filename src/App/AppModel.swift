import AppKit
import Combine

struct Card: Identifiable {
    struct Section: Identifiable { let id: String, name: String, senses: [Sense]; var isThesaurus: Bool { thesaurusIDs.contains(id) } }
    let word: String, title: String, pron: String, sections: [Section]
    var language: Foreign? = nil   // 철자만으로는 영어와 구별되지 않는 언어의 말
    var spoken: [Spoken] = []      // 읽어 줄 말. 발음이 둘 이상이면(record) 차례로 모두 읽는다.
    var tongue: Tongue? { Tongue.of(word, language: language) }
    var id: String { word }

    /// 단어장에 넣을 대표 뜻과 예문
    var summary: (meaning: String, example: String) {
        let main = sections.filter { !$0.isThesaurus }.prefix(2)
        return (main.compactMap { $0.senses.first }.map { ($0.pos.isEmpty ? "" : "[\($0.pos)] ") + $0.meaning }.joined(separator: "\n"),
                main.flatMap(\.senses).first { !$0.example.isEmpty }?.example ?? "")
    }
}

struct Comparison {
    var cards: [Card] = [], missing: [String] = [], candidates: [Translation] = []
    var toolkit: [[String]] = [], rightWord: (heading: String, text: String)? = nil
}

/// 사전 조회. 화면이 멈추지 않도록 별도 대기열에서 차례로 처리한다.
final class Lookup: @unchecked Sendable {
    private let queue = DispatchQueue(label: "macdic.lookup", qos: .userInitiated)
    private let dicts = Dictionaries()
    var isAvailable: Bool { dicts != nil }

    func run<T>(_ body: @escaping (Dictionaries) -> T) async -> T? {
        guard let dicts else { return nil }
        return await withCheckedContinuation { c in queue.async { c.resume(returning: body(dicts)) } }
    }

    /// 앱을 켠 뒤에 사전 앱에서 내려받거나 체크를 바꾼 사전을 따라간다. 확인하는 동안에도 단어는 찾을 수 있다.
    func refresh() async {
        guard isAvailable else { return }
        guard let now = await Task.detached(priority: .utility, operation: { Dictionaries.statusNow() }).value else { return }
        await run { _ = $0.add(now.files); $0.setActive(now.active) }
    }

    func compare(_ input: [String], selection: Selection, languages: [Foreign] = [], origins: [String: Foreign] = [:]) async -> Comparison {
        await run { d in
            var out = Comparison(), words = input
            let ids = selection.usable(in: d)
            // 우리말 하나를 넣으면 알맞은 영어 단어 셋을 골라 비교한다.
            if words.count == 1, isHangul(words[0]), d.isAvailable(koID) {
                out.candidates = translations(of: words[0], in: d, english: englishIDs.first(where: ids.contains))
                let good = out.candidates.filter(\.confirmed)
                if !out.candidates.isEmpty { words = (good.isEmpty ? out.candidates : good).prefix(3).map(\.candidate.word) }
                // 철자가 영어 후보와 같은 말(table)은 단추로 구별할 수 없으므로 뺀다.
                let english = out.candidates, spelled = Set(english.map { $0.candidate.word.lowercased() })
                let more = languages.flatMap { l in
                    foreignWords(l, of: input[0], from: english, in: d, max: languages.count > 1 ? 4 : 6).filter { !spelled.contains($0.word.lowercased()) }.map {
                        Translation(candidate: Candidate(word: $0.word, label: "", hanja: "", examples: [], isNoun: false), korean: ([$0.reading] + $0.through.prefix(4)).filter { !$0.isEmpty }.joined(separator: ", "), definition: nil, confirmed: false, exact: false, language: l)
                    }
                }
                out.candidates = english.prefix(20 - more.count) + more
            }
            for w in words {
                if let c = Self.card(w, d, ids, origins[w.lowercased()]) { out.cards.append(c) } else { out.missing.append(w) }
            }
            if let t = d.isAvailable(thesaurusIDs[0]) ? thesaurusIDs[0] : nil {
                let entries = words.filter { origins[$0.lowercased()] == nil }.flatMap { d.entries(t, $0) }
                out.toolkit = entries.first { !$0.toolkit.isEmpty }?.toolkit ?? []
                for e in entries {
                    guard var r = e.rightWord else { continue }
                    if let see = r.see { guard let to = d.entries(t, see).lazy.compactMap(\.rightWord).first(where: { $0.see == nil }) else { continue }; r = to }
                    out.rightWord = (r.heading, r.text)
                    break
                }
            }
            return out
        } ?? Comparison()
    }

    private static func card(_ w: String, _ d: Dictionaries, _ ids: [String], _ language: Foreign?) -> Card? {
        var title = w, pron = "", language = language, readings: [(pron: String, ipa: String)] = []
        let sections = (language.map { l in ids.filter(l.dictionaries.contains) } ?? inOrder(ids, for: w)).compactMap { id -> Card.Section? in
            let entries = d.entries(id, w, in: language)
            // 가나로 찾으면 소리가 같은 단어가 섞이므로, 단어마다 첫 뜻 앞에 표제어를 적는다.
            let senses = entries.flatMap { e -> [Sense] in
                var list = e.senses
                if isKana(w), e.title != w, !list.isEmpty { list[0].meaning = "\(e.title): " + list[0].meaning }
                return list
            }
            guard let first = entries.first, !senses.isEmpty else { return nil }
            if pron.isEmpty, !isHanOrKana(w) { (title, pron) = (language.map { $0.headword(w) != w } == true ? w : first.title, first.pron); readings = Array(d.readings(id, w).prefix(3)) }
            return Card.Section(id: id, name: d.name(id), senses: Array(senses.prefix(12)))
        }
        // 직접 입력했어도 그 언어의 사전에만 있으면 그 언어의 말이다.
        if language == nil { language = Foreign.allCases.first { l in l.isLatin && sections.allSatisfy { l.dictionaries.contains($0.id) } && d.entries(l.id, w).first?.isFromEnglish != true } }
        if !readings.isEmpty { pron = readings.map(\.pron).joined(separator: "|  |") }
        let spoken = readings.isEmpty ? [Spoken(text: w)] : readings.map { Spoken(text: w, ipa: $0.ipa) }
        return sections.isEmpty ? nil : Card(word: w, title: title, pron: pron, sections: sections, language: language, spoken: spoken)
    }
}

@MainActor final class AppModel: ObservableObject {
    enum Tab: CaseIterable { case compare, notebook, settings
        var title: String { switch self { case .compare: loc("찾기·비교"); case .notebook: loc("단어장"); case .settings: loc("설정") } }
    }
    enum AI: Equatable { case none, writing(String), done(String), message(String)
        var text: String { switch self { case .writing(let t), .done(let t): t; default: "" } }
    }

    @Published var tab = Tab.compare { didSet { settingsStart = "hotkey" } }
    private(set) var settingsStart = "hotkey"   // 설정을 열 때 처음 놓이는 자리
    @Published var input = ""
    @Published var sentence = ""
    @Published private(set) var result = Comparison()
    @Published private(set) var isSearching = false
    @Published private(set) var ai = AI.none
    @Published private(set) var blocked: Explainer.Blocked?   // Apple AI를 쓸 수 없는 까닭. 쓸 수 있으면 nil
    var checkAI: () -> Explainer.Blocked? = { Explainer.blocked }
    var suggestAI: @Sendable (_ query: String, _ meaning: String, _ example: String) async throws -> [String] = { try await Explainer.suggest($0, meaning: $1, example: $2) }
    @Published private(set) var selection: Selection
    @Published private(set) var dictionaries: [Dict] = []   // 사전 앱에서 체크했고 이 Mac에 내려받은 사전
    @Published var selectedNote: UUID?
    @Published var isFirstRun = false
    @Published private(set) var hasImported = false   // 다른 Mac의 설정을 가져왔는지
    @Published var focusRequest = 0   // 창을 열 때마다 화면의 첫 자리에 초점을 둔다.
    @Published var isFromQuick = false   // 큰 창을 검색창에서 열었는지. 그렇다면 Esc로 검색창에 돌아간다.
    let tabKey = PassthroughSubject<Int, Never>(), findKey = PassthroughSubject<Void, Never>()   // Tab(1), ⇧Tab(-1), ⌘F
    @Published var language = Language.current { didSet { Language.current = language; onLanguage(); if case .none = ai {} else { explain() } } }
    /// 우리말로 찾을 때 함께 볼 언어. 한영사전과 그 언어의 사전을 모두 켰을 때만 쓴다.
    @Published var wanted = AppModel.savedLanguages ?? [] { didSet {
        UserDefaults.standard.set(wanted.map(\.rawValue).sorted(), forKey: "alsoLanguages")
        UserDefaults.standard.set(wanted.contains(.ja), forKey: "koreanToJapanese")   // 이전 버전으로 돌아가도 이어지게 한다.
    } }
    private static var savedLanguages: Set<Foreign>? {
        if let all = UserDefaults.standard.stringArray(forKey: "alsoLanguages") { return Set(all.compactMap(Foreign.init)) }
        return UserDefaults.standard.object(forKey: "koreanToJapanese") == nil ? nil : UserDefaults.standard.bool(forKey: "koreanToJapanese") ? [.ja] : []
    }
    func has(_ id: String) -> Bool { dictionaries.contains { $0.id == id } }
    func canFind(_ l: Foreign) -> Bool { [koID, l.id].allSatisfy { selection.ids.contains($0) && has($0) } }
    var languages: [Foreign] { Foreign.allCases.filter { wanted.contains($0) && canFind($0) } }
    private(set) var origins: [String: Foreign] = [:]   // 다른 언어의 목록에서 고른 단어(소문자)와 그 언어
    let hotKeys = HotKeyCenter(), updates = Updates(), keyboard = ForcedKeyboard(), speaker = Speaker()
    let lookup = Lookup(), notebook: Notebook, share: WordShare
    var onSaved: () -> Void = {}, onLanguage: () -> Void = {}
    private var checkedAt = Date.distantPast, isChecking = false
    private var work: Task<Void, Never>?, aiWork: Task<Void, Never>?
    private var usages: [String: String] = [:]
    private var related: Set<String> = []   // 지금 비교와 이어지는 단어: 찾은 말, 결과 단어, 영어 후보

    /// drive: iCloud Drive 폴더. 주지 않으면 시험으로 보고 진짜 iCloud를 건드리지 않는다.
    init(folder: URL, drive: URL? = nil) {
        selection = Selection(folder: folder)
        notebook = Notebook(folder: folder)
        share = WordShare(notebook: notebook, drive: drive ?? folder.appendingPathComponent("iCloudDrive"))
        share.settings = { [weak self] in
            self.map { SharedSettings(language: $0.language.rawValue, hotKey: $0.hotKeys.current, splitLanguages: UserDefaults.standard.bool(forKey: "splitLanguages"), dictionaries: $0.selection.ids.sorted(), koreanToJapanese: $0.wanted.contains(.ja), alsoLanguages: $0.wanted.map(\.rawValue).sorted()) }
        }
    }

    /// 설정의 정보 묶음을 연다.
    func openAbout() { tab = .settings; settingsStart = "changes" }

    func search() {
        let words = wordsToCompare(input)
        work?.cancel(); aiWork?.cancel(); ai = .none
        guard !words.isEmpty else { result = Comparison(); return }
        // 쓰려는 문장은 그때 비교하던 단어를 위한 것이다. 겹치는 단어가 하나도 없으면 새로 찾는 것이므로 비운다.
        let asked = Set(words.map { $0.lowercased() })
        if related.isDisjoint(with: asked) { (sentence, related) = ("", asked) } else { related.formUnion(asked) }
        origins = origins.filter { asked.contains($0.key) }
        isSearching = true
        work = Task {
            let found = await lookup.compare(words, selection: selection, languages: languages, origins: origins)
            guard !Task.isCancelled else { return }
            (result, isSearching) = (found, false)
            related.formUnion(found.cards.map { $0.word.lowercased() } + found.candidates.map { $0.candidate.word.lowercased() })
            if found.cards.count > 1 { explain() }
        }
    }

    /// adding: 비교할 단어를 이어서 입력하려는 경우. 단어가 하나이면 뒤에 쉼표를 붙여 둔다.
    func compare(_ words: [String], adding: Bool = false, origins: [String: Foreign] = [:]) {
        self.origins = origins
        tab = .compare
        input = words.joined(separator: ", ") + (adding && words.count == 1 && !isHangul(words[0]) ? ", " : "")
        search()
    }

    /// 비교하는 단어를 차례로 읽는다.
    func sayCards() { if tab == .compare { speaker.say(result.cards.filter(canSay).flatMap(\.spoken)) } }
    func canSay(_ card: Card) -> Bool { card.tongue == speaker.language }

    /// 지금 비교하는 단어 (소문자)
    var compared: Set<String> { Set(result.cards.map { $0.word.lowercased() }) }

    /// 지금 비교에 단어를 더하거나 뺀다.
    func toggle(_ word: String) {
        var words = result.cards.map(\.word)
        if let i = words.firstIndex(where: { $0.lowercased() == word.lowercased() }) { if words.count > 1 { words.remove(at: i) } } else { words = words.suffix(3) + [word] }
        let keep = result.candidates
        if let l = keep.first(where: { $0.candidate.word == word })?.language, l.isLatin { origins[word.lowercased()] = l }
        input = words.joined(separator: ", ")
        search()
        if !keep.isEmpty { let w = work; Task { await w?.value; result.candidates = keep } }
    }

    /// Apple AI를 쓸 수 있는지 다시 확인한다. 막혀서 안내만 보이던 비교는 풀리는 대로 설명을 만든다.
    func refreshAI() {
        let was = blocked, now = checkAI()
        if was != now { blocked = now }
        if let was, was != now, ai == .message(was.text) { explain() }
    }

    func explain() {
        aiWork?.cancel()
        let now = checkAI()
        if blocked != now { blocked = now }
        if let now { ai = .message(now.text); return }
        let cards = result.cards, names = Language.code + ":" + cards.map { $0.title + ($0.language.map { "/\($0)" } ?? "") }.joined(separator: ","), situation = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        ai = .writing("")
        aiWork = Task {
            do {
                var choice = ""
                if !situation.isEmpty {
                    for try await text in Explainer.choose(cards, for: situation) { choice = text; if Task.isCancelled { return }; ai = .writing(text) }
                    choice += "\n\n"
                }
                // 문장만 바꿔 다시 물을 때는 앞서 만든 단어 설명을 그대로 쓴다.
                if usages[names] == nil {
                    var usage = ""
                    for try await text in Explainer.usage(cards) { usage = text; if Task.isCancelled { return }; ai = .writing(choice + text) }
                    if Task.isCancelled { return }
                    usages[names] = usage
                }
                ai = .done(choice + (usages[names] ?? ""))
            } catch { if !Task.isCancelled { ai = .message(loc("설명을 만들지 못했습니다. 아래 사전 뜻을 참고하세요.")) } }
        }
    }

    /// 책갈피 단추: 단어장에 없으면 저장하고, 있으면 뺀다.
    func toggleSaved(_ card: Card) {
        if notebook.remove(words: [card.title]) { return }
        let s = card.summary
        if notebook.add(words: [card.title], meaning: s.meaning, example: s.example, origins: Self.origins([card])) != nil { onSaved() }
    }

    func toggleSavedComparison() {
        if notebook.remove(words: result.cards.map(\.title)) { return }
        let meaning = result.cards.map { c in "\(c.title): " + (c.sections.first?.senses.first?.meaning ?? "") }.joined(separator: "\n")
        var memo = ""
        if case .done(let t) = ai { memo = t }
        if notebook.add(words: result.cards.map(\.title), meaning: meaning, example: sentence, memo: memo, origins: Self.origins(result.cards)) != nil { onSaved() }
    }
    private static func origins(_ cards: [Card]) -> [String: Foreign] { Dictionary(cards.compactMap { c in c.language.map { (c.title.lowercased(), $0) } }) { a, _ in a } }

    /// 처음 실행할 때의 준비. 키보드는 ForcedKeyboard가 찾아 저장했고 언어는 시스템 설정을 따르므로, 여기서는 이 Mac에 있는 사전을 고른다.
    func prepareFirstRun() async {
        let available = await lookup.run(\.available) ?? []
        try? selection.chooseFirst(from: available)
        isFirstRun = true
    }

    /// 처음 실행하면 iCloud 동기화를 켜고, 다른 Mac에서 쓰던 설정이 있으면 시작값으로 쓴다. iCloud를 쓰지 않는 Mac에서는 그냥 둔다.
    func startCloud() async {
        guard share.isCloudAvailable, share.folder == nil else { return }
        let first = selection.ids
        await share.setCloud(true)
        guard share.isCloud, let s = await share.settingsFromOthers() else { return }
        // 기다리는 동안 사용자가 직접 정한 것은 바꾸지 않는다.
        if language == .system, let l = Language(rawValue: s.language), l != .system { language = l }
        if Self.savedLanguages == nil, let all = s.alsoLanguages?.compactMap(Foreign.init) ?? s.koreanToJapanese.map({ $0 ? [.ja] : [] }) { wanted = Set(all) }
        if UserDefaults.standard.object(forKey: "splitLanguages") == nil { UserDefaults.standard.set(s.splitLanguages, forKey: "splitLanguages") }
        let here = Set(await lookup.run(\.available) ?? []).intersection(s.dictionaries)
        if selection.ids == first, !here.isEmpty { try? selection.choose(here) }
        if hotKeys.current == nil, let key = s.hotKey { hotKeys.change(to: key) }
        hasImported = true
    }

    struct Dict: Equatable { let id: String, name: String }

    /// 사전 앱에서 체크하거나 체크를 끈 사전을 목록에 반영한다. after: 마지막으로 확인한 지 이만큼(초) 지났을 때만 확인한다.
    func refreshDictionaries(after seconds: TimeInterval = 0) async {
        guard !isChecking, Date().timeIntervalSince(checkedAt) >= seconds else { return }
        isChecking = true
        defer { (isChecking, checkedAt) = (false, Date()) }
        if dictionaries.isEmpty { await listDictionaries() }   // 아는 것부터 바로 보여 준다.
        await lookup.refresh()
        await listDictionaries()
        // 사전이 하나도 없던 Mac에서는 처음 내려받은 사전을 켜 준다.
        if isFirstRun, selection.ids.isEmpty, !dictionaries.isEmpty { try? selection.chooseFirst(from: dictionaries.map(\.id)) }
    }

    private func listDictionaries() async {
        let now = await lookup.run { d in d.available.map { Dict(id: $0, name: d.name($0)) } } ?? []
        if now != dictionaries { dictionaries = now }
    }

    func setDictionary(_ id: String, on: Bool) {
        guard selection.ids.contains(id) != on else { return }
        try? selection.toggle(id)
        // 영어와 짝을 이룬 사전을 켜면 그 언어도 함께 보게 한다. 필요 없으면 언어 스위치만 끌 수 있다.
        if on, let l = Foreign.allCases.first(where: { $0.id == id }) { wanted.insert(l) }
        if !result.cards.isEmpty { search() }
    }
}

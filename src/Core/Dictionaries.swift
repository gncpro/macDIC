// macOS 기본 사전 조회와 본문 해석
// 사전별 조회는 비공개 API(DictionaryServices)를 쓴다.
import CoreServices
import Foundation

// MARK: - 사전 연결

typealias CopyFn = @convention(c) () -> Unmanaged<CFTypeRef>?
typealias StrFn = @convention(c) (CFTypeRef) -> Unmanaged<CFString>?
typealias URLFn = @convention(c) (CFTypeRef) -> Unmanaged<CFURL>?
typealias SearchFn = @convention(c) (CFTypeRef, CFString, Int, Int) -> Unmanaged<CFArray>?
typealias OpenFn = @convention(c) (CFURL) -> Unmanaged<CFTypeRef>?
typealias DataFn = @convention(c) (CFTypeRef, Int) -> Unmanaged<CFString>?

final class Dictionaries: @unchecked Sendable {   // 동시에 쓰는 조회는 lock으로 보호한다.
    enum Method: Int { case exact = 0, prefix = 1 }
    private let search: SearchFn, headword: StrFn, data: DataFn, nameOf: StrFn, identify: StrFn, urlOf: URLFn, openAt: OpenFn?
    private var byID: [String: CFTypeRef] = [:]
    private var active: [String]?   // 사전 앱에서 체크한 사전 ID(사전 앱의 순서). 알 수 없으면 nil이고, 그때는 내려받은 사전을 모두 쓴다.
    private var parsed: [String: Entry] = [:]   // 긴 본문을 되풀이해 해석하지 않도록 본문별로 보관
    private let lock = NSRecursiveLock()   // 사전 API는 한 번에 하나씩 부르고, 본문 해석만 동시에 한다.

    init?() {
        let path = "/System/Library/Frameworks/CoreServices.framework/Frameworks/DictionaryServices.framework/DictionaryServices"
        guard let h = dlopen(path, RTLD_NOW),
              let pAll = dlsym(h, "DCSCopyAvailableDictionaries"), let pID = dlsym(h, "DCSDictionaryGetIdentifier"),
              let pSearch = dlsym(h, "DCSCopyRecordsForSearchString"), let pHead = dlsym(h, "DCSRecordGetHeadword"),
              let pData = dlsym(h, "DCSRecordCopyData"), let pName = dlsym(h, "DCSDictionaryGetName"),
              let pURL = dlsym(h, "DCSDictionaryGetURL") else { return nil }
        search = unsafeBitCast(pSearch, to: SearchFn.self)
        headword = unsafeBitCast(pHead, to: StrFn.self)
        data = unsafeBitCast(pData, to: DataFn.self)
        nameOf = unsafeBitCast(pName, to: StrFn.self)
        urlOf = unsafeBitCast(pURL, to: URLFn.self)
        identify = unsafeBitCast(pID, to: StrFn.self)
        openAt = dlsym(h, "DCSDictionaryCreate").map { unsafeBitCast($0, to: OpenFn.self) }
        guard let set = unsafeBitCast(pAll, to: CopyFn.self)()?.takeRetainedValue() as? NSSet else { return nil }
        for d in set.allObjects {
            if let id = identify(d as CFTypeRef)?.takeUnretainedValue() as String? { byID[id] = d as CFTypeRef }
        }
        if let p = dlsym(h, "DCSGetActiveDictionaries"), let on = unsafeBitCast(p, to: CopyFn.self)()?.takeUnretainedValue() as? NSArray {
            active = on.compactMap { identify($0 as CFTypeRef)?.takeUnretainedValue() as String? }
        }
    }

    /// 이 Mac에 파일이 있는 사전과 그 위치. 사전 앱에서 체크를 끈 사전도 파일은 남는다.
    var files: [String: String] {
        Dictionary(uniqueKeysWithValues: byID.keys.filter(hasFile).compactMap { id in path(id).map { (id, $0) } })
    }

    /// macOS 목록에는 있지만 아직 내려받지 않은 사전
    var notDownloaded: [String] { byID.keys.filter { $0 != "com.apple.dictionary.Wikipedia" && !hasFile($0) }.sorted() }

    private func path(_ id: String) -> String? { byID[id].flatMap { urlOf($0)?.takeUnretainedValue() as URL? }?.path }

    /// macOS는 프로세스마다 사전 목록을 한 번만 만든다. 켜져 있는 동안 내려받거나 새로 바뀐 사전은 파일 위치로 직접 연다. 달라진 것이 있으면 true.
    func add(_ found: [String: String]) -> Bool {
        lock.withLock {
            var changed = false
            for (id, file) in found where !hasFile(id) || path(id) != file {
                guard FileManager.default.fileExists(atPath: file), let d = openAt?(URL(fileURLWithPath: file) as CFURL)?.takeRetainedValue(),
                      identify(d)?.takeUnretainedValue() as String? == id else { continue }
                byID[id] = d
                changed = true
            }
            return changed
        }
    }

    /// 사전 앱에서 체크한 사전이 바뀌면 따라간다.
    func setActive(_ ids: [String]?) { lock.withLock { active = ids } }

    /// 지금 이 Mac의 사전 상태. 새로 실행한 쪽이 JSON으로 내보낸다.
    struct Status: Codable { var files: [String: String], active: [String]? }
    var status: Status { Status(files: files, active: active) }

    static let listArgument = "--list-dictionaries"

    /// 이 프로그램을 새로 실행해 지금 내려받고 체크한 사전을 알아낸다. 화면은 띄우지 않는다. 알아내지 못하면 nil.
    static func statusNow() -> Status? {
        guard let program = Bundle.main.executableURL else { return nil }
        let task = Process(), out = Pipe()
        (task.executableURL, task.arguments, task.standardOutput, task.standardError) = (program, [listArgument], out, FileHandle.nullDevice)
        guard (try? task.run()) != nil else { return nil }
        DispatchQueue.global().asyncAfter(deadline: .now() + 10) { if task.isRunning { task.terminate() } }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        return try? JSONDecoder().decode(Status.self, from: data)
    }

    /// statusNow()가 새로 실행한 쪽에서 목록을 내보낸다.
    static func printStatus() {
        if let s = Dictionaries()?.status, let data = try? JSONEncoder().encode(s) { FileHandle.standardOutput.write(data) }
    }

    /// 이 Mac에 사전 파일이 실제로 있는지. 목록에만 있는 사전과 온라인 위키백과는 제외된다.
    private func hasFile(_ id: String) -> Bool {
        guard id != "com.apple.dictionary.Wikipedia", let d = byID[id],
              let url = urlOf(d)?.takeUnretainedValue() as URL?, url.isFileURL else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    /// 쓸 수 있는 사전인지. 사전 앱에서 체크를 끈 사전은 파일이 남아 있어도 없는 것으로 본다.
    func isAvailable(_ id: String) -> Bool { lock.withLock { hasFile(id) && active?.contains(id) != false } }

    func name(_ id: String) -> String { byID[id].flatMap { nameOf($0)?.takeUnretainedValue() as String? } ?? id }

    /// 쓸 수 있는 사전 ID. 사전 앱에서 정한 순서로 둔다. 그 순서를 모르면 잘 아는 사전을 먼저, 나머지는 이름순으로 둔다.
    var available: [String] {
        if let active { return active.filter(isAvailable) }
        let ids = byID.keys.filter(hasFile), known = Style.known.map(\.id)
        return known.filter(ids.contains) + ids.filter { !known.contains($0) }.sorted { name($0) < name($1) }
    }

    private func records(_ id: String, _ q: String, _ m: Method, _ max: Int) -> [CFTypeRef] {
        // 내려받지 않은 사전은 조회만 해도 macOS가 자동으로 내려받으므로 여기서 막는다.
        guard isAvailable(id), let d = byID[id], let a = search(d, q as CFString, m.rawValue, max)?.takeRetainedValue() as NSArray? else { return [] }
        return a.map { $0 as CFTypeRef }
    }

    func headwords(_ id: String, prefix q: String, max: Int) -> [String] {
        lock.withLock { records(id, q, .prefix, max).compactMap { headword($0)?.takeUnretainedValue() as String? } }
    }

    /// 검색어에 걸린 표제어 항목들. 같은 항목은 한 번만 돌려준다.
    func pages(_ id: String, _ q: String) -> [Entry] {
        let html = lock.withLock { records(id, q, .exact, 10).compactMap { data($0, 0)?.takeRetainedValue() as String? } }
        var seen = Set<String>()
        return html.compactMap { h in
            guard Thread.isMainThread else { return Entry(html: h) }   // XML 객체는 스레드끼리 나눠 쓰지 않는다.
            if let e = lock.withLock({ parsed[h] }) { return e }
            guard let e = Entry(html: h) else { return nil }
            lock.withLock { parsed[h] = e }
            return e
        }.filter { seen.insert($0.id).inserted }
    }

    /// 표제어가 검색어와 똑같은 항목(대소문자 포함)을 앞에 두고 돌려준다.
    func entries(_ id: String, _ q: String, findPhrase: Bool = true) -> [Entry] {
        let hits = pages(id, q).compactMap { $0.scoped(to: q) }
        guard !hits.isEmpty else { return findPhrase && q.contains(" ") ? phrase(id, q) : [] }
        let all = hits + hits.flatMap(\.derived)
        func rank(_ e: Entry) -> Int {
            if e.title.compare(q, options: .diacriticInsensitive) == .orderedSame { return 0 }
            return key(e.title) == key(q) ? 1 : 2
        }
        return (0...2).flatMap { r in all.filter { rank($0) == r } }
    }

    /// 검색 색인에 없는 숙어를 핵심 단어의 본문에서 찾는다. 숙어 항목이 없으면 그 숙어가 나오는 뜻과 예문을 쓴다.
    private func phrase(_ id: String, _ q: String) -> [Entry] {
        let tokens = key(q).split(separator: " ").map(String.init)
        // keep in touch → keep in touch with …, in order to → in order to do something
        for h in headwords(id, prefix: q, max: 10) {
            let t = key(h).split(separator: " ").map(String.init)
            if t.starts(with: tokens), t.dropFirst(tokens.count).allSatisfy({ functionWords.contains($0) || $0 == "do" || $0 == "doing" }) {
                let hits = pages(id, h).compactMap { $0.scoped(to: h) }
                if !hits.isEmpty { return hits }
            }
        }
        let core = tokens.filter { !functionWords.contains($0) }.sorted { $0.count > $1.count }
        var used: [Entry] = []
        for word in (core.isEmpty ? tokens : core).prefix(3) {
            let found = pages(id, word)
            for e in found {
                // looking forward to → look forward to
                let base = tokens.map { $0 == word ? key(e.title) : $0 }.joined(separator: " ")
                let hits = e.phrases(matching: [key(q), base])
                if !hits.isEmpty { return hits }
                if let u = e.using(key(q)) ?? e.using(base) { used.append(u) }
            }
        }
        return Array(used.prefix(3))
    }
}

// MARK: - 본문 해석

extension XMLElement {
    var classes: Set<Substring> { Set((attribute(forName: "class")?.stringValue ?? "").split(separator: " ")) }
    var elements: [XMLElement] { (children ?? []).compactMap { $0 as? XMLElement } }

    /// 조건에 맞는 하위 요소. skip 안쪽은 찾지 않는다.
    func all(_ cls: Substring, skip: Set<Substring> = []) -> [XMLElement] {
        elements.flatMap { e -> [XMLElement] in
            let c = e.classes
            if c.contains(cls) { return [e] }
            return c.isDisjoint(with: skip) ? e.all(cls, skip: skip) : []
        }
    }
    func first(_ cls: Substring, skip: Set<Substring> = []) -> XMLElement? { all(cls, skip: skip).first }
    var text: String { clean(stringValue ?? "") }
}

func clean(_ s: String) -> String {
    var t = s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    for (a, b) in [(" ;", ";"), (" ,", ","), ("〔 ", "〔"), (" 〕", "〕")] { t = t.replacingOccurrences(of: a, with: b) }
    return t.trimmingCharacters(in: CharacterSet(charactersIn: " ;:,"))
}

/// note: 제목에서는 빼고 크게 보기에만 넣는 문형·어법 설명, sound: 품사마다 발음이 다를 때(record) 그 품사의 발음
struct Sense { var pos = "", meaning = "", example = "", note = "", examples: [String] = [], sound = "" }

/// 비교용 표기: 소문자로 바꾸고 글자·숫자가 아닌 것은 띄어쓰기로 본다.
func key(_ s: String) -> String {
    s.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "'" && $0 != "’" }.joined(separator: " ")
}

let functionWords: Set<String> = ["a", "an", "the", "of", "to", "in", "on", "at", "by", "for", "with", "as", "up", "out", "off", "from", "be", "is", "it",
                                  "and", "or", "one's", "my", "your", "his", "her", "its", "our", "their", "someone", "something", "oneself"]

/// 숙어 비교용 표기: one's/your처럼 바뀌는 자리를 맞추고, 괄호와 줄임표는 뺀다. "A/B"는 둘로 나눈다.
func phraseKeys(_ s: String) -> [String] {
    let plain = s.replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: #"\([^)]*\)|\[[^\]]*\]"#, with: " ", options: .regularExpression)
    return plain.split(separator: "/").map { part in
        key(String(part)).split(separator: " ").compactMap { t -> String? in
            if ["my", "your", "his", "her", "its", "our", "their", "someone's", "somebody's"].contains(t) { return "one's" }
            if ["myself", "yourself", "himself", "herself", "themselves", "ourselves"].contains(t) { return "oneself" }
            return ["something", "someone", "somebody"].contains(t) ? nil : String(t)
        }.joined(separator: " ")
    }.filter { !$0.isEmpty }
}

struct Candidate { let word: String; var label: String; let hanja: String, examples: [String], isNoun: Bool }

/// "a wild[vagrant] fancy (지불의)" → ("wild fancy", "(지불의)")
func englishWord(_ s: String) -> (word: String, hint: String) {
    let han = #"\p{Hangul}"#
    func drop(_ t: String, _ p: String) -> String { t.replacingOccurrences(of: p, with: "", options: .regularExpression) }
    var hint = ""
    if let m = s.range(of: #"\([^()]*"# + han + #"[^()]*\)"#, options: .regularExpression), !s[m].contains("▶"), !s[m].contains("※") { hint = String(s[m]) }
    var t = drop(s, #"《[^》]*》|（[^）]*）|『[^』]*』|〔[^〕]*〕|\[[^\]]*\]|\([^()]*\)"#)
    if let k = t.range(of: han, options: .regularExpression) { t = String(t[..<k.lowerBound]) }   // 뒤에 붙은 우리말 설명
    t = drop(t, "☞.*")   // "allot.☞분배하다"처럼 다른 항목을 가리키는 표시
    t = drop(clean(t).trimmingCharacters(in: CharacterSet(charactersIn: " .;,:")), #"^(an?|the) (?=\S)"#)
    return t.range(of: "^[A-Za-z]", options: .regularExpression) == nil ? ("", "") : (t, hint)
}

struct Entry {
    let id: String, title: String, pron: String
    var hanja: String { root.first("hvg")?.first("hv")?.text ?? "" }
    private let root: XMLElement, isPhrase: Bool
    private var picked: [Sense]? = nil

    private init(id: String, title: String, pron: String = "", root: XMLElement, isPhrase: Bool) {
        (self.id, self.title, self.pron, self.root, self.isPhrase) = (id, title, pron, root, isPhrase)
    }

    init?(html: String) {
        guard let start = html.range(of: "<html"),
              let doc = try? XMLDocument(xmlString: String(html[start.lowerBound...]), options: [.nodeLoadExternalEntitiesNever, .nodePreserveWhitespace]),
              let entry = doc.rootElement()?.first("entry") ?? doc.rootElement()?.elements(forName: "body").first?.elements.first else { return nil }
        // 표제어에 발음이 없고 품사마다 있으면 첫 품사의 것을 쓴다. 파생어(recordable)의 발음은 쓰지 않는다.
        let sound = entry.first("ph", skip: Self.sub.union(["gramb", "sg"]))?.text ?? (entry.all("gramb", skip: Self.sub) + entry.all("se1", skip: Self.sub)).lazy.map(Self.sound).first { !$0.isEmpty } ?? ""
        self.init(id: entry.attribute(forName: "id")?.stringValue ?? UUID().uuidString,
                  title: entry.attribute(forName: "d:title")?.stringValue ?? entry.first("hw")?.text ?? entry.elements(forName: "h1").first?.text ?? "",
                  pron: sound.contains(where: \.isLetter) ? sound : "", root: entry, isPhrase: false)   // 일본어 사전의 악센트 번호(0, 1…)는 발음이 아니다.
    }

    /// 본문 안의 숙어·구동사 묶음과 그 이름
    private var blocks: [(label: String, node: XMLElement)] {
        (root.all("idmsec").map { ($0.first("idm")?.text ?? "", $0) } + root.all("subEntry").map { ($0.first("l")?.text ?? "", $0) }).filter { !$0.0.isEmpty }
    }

    /// 표제어 항목 전체, 또는 검색어가 숙어·구동사이면 그 하위 항목만 돌려준다.
    func scoped(to query: String) -> Entry? {
        let q = key(query)
        if key(title) == q { return self }
        if let b = blocks.first(where: { key($0.label) == q }) { return Entry(id: id + "#" + q, title: b.label, root: b.node, isPhrase: true) }
        if let d = derived.first(where: { key($0.title) == q }) { return d }
        // 여러 낱말을 찾았는데 한 낱말 항목만 걸리면 다른 뜻이므로 버린다.
        return q.contains(" ") && !key(title).contains(" ") ? nil : self
    }

    /// 제안 → 제안하다처럼 본문 안에 따로 풀이한 파생어
    var derived: [Entry] {
        isPhrase ? [] : root.all("drvsec").compactMap { d in
            guard let name = d.first("drv")?.text, !name.isEmpty else { return nil }
            return Entry(id: id + "#" + name, title: name, root: d, isPhrase: false)
        }
    }

    func phrases(matching queries: [String]) -> [Entry] {
        let wanted = Set(queries.flatMap(phraseKeys))
        return blocks.filter { !wanted.isDisjoint(with: phraseKeys($0.label)) }
            .map { Entry(id: id + "#" + $0.label, title: $0.label, root: $0.node, isPhrase: true) }.filter { !$0.senses.isEmpty }
    }

    /// 숙어가 뜻풀이나 예문에 나오는 뜻만 남긴 항목
    func using(_ q: String) -> Entry? {
        func has(_ s: String) -> Bool { (" " + key(s) + " ").contains(" " + q + " ") }
        let all = (root.first("gramb") != nil ? translations : definitions(all: true))
        let direct = all.filter { has($0.meaning) || has($0.note) }
        let byExample = all.compactMap { s -> Sense? in
            guard !has(s.meaning), !has(s.note), let ex = s.examples.first(where: has) else { return nil }
            var t = s; t.example = ex; return t
        }
        guard !(direct + byExample).isEmpty else { return nil }
        var e = self; e.picked = Array((direct + byExample).prefix(3)); return e
    }

    /// 품사 묶음의 머리에 적힌 발음. "-kɔːd"처럼 줄여 쓴 것과 활용형의 발음은 쓰지 않는다.
    private static func sound(_ group: XMLElement) -> String {
        let s = group.elements.first { $0.classes.contains("x_xdh") }?.first("ph", skip: ["infg", "frmg"])?.text ?? ""
        return s.contains(where: \.isLetter) && !s.contains("-") && !s.contains("–") ? s : ""
    }

    private static let sub: Set<Substring> = ["subEntryBlock", "subEntry", "idmsec", "idmb", "drvsec"]
    /// 뜻이 아닌 부분: 번호, 품사, 예문, 하위 뜻, 숙어
    private static let notMeaning: Set<Substring> = sub.union(["sn", "x_xdh", "x_xoh", "ps", "gr", "idm", "exg", "semb", "xrg", "box"])

    /// 본문 구조를 보고 알맞은 방식으로 뜻을 뽑는다. 모르는 구조이면 본문 글자를 그대로 쓴다.
    var senses: [Sense] {
        if let picked { return picked }
        if root.classes.contains("idmsec") || root.first("gramb") != nil { return translations }
        let found = synonyms.isEmpty ? definitions() : synonyms
        if !found.isEmpty { return found }
        let body = clean(root.elements.filter { $0.name != "h1" && $0.classes.isDisjoint(with: ["hg", "hwg", "l"]) }.map { $0.stringValue ?? "" }.joined(separator: " "))
        return body.isEmpty ? [] : [Sense(meaning: String(body.prefix(500)))]
    }

    /// 영한사전처럼 번역어로 풀이한 사전
    private var translations: [Sense] {
        func senses(_ e: XMLElement, _ pos: String, _ sound: String = "") -> [Sense] {
            var m = clean(e.elements.filter { $0.classes.isDisjoint(with: Self.notMeaning) }.map { $0.stringValue ?? "" }.joined())
            var notes = e.elements.filter { $0.classes.contains("box") }.map(\.text)
            let examples = e.elements.filter { $0.classes.contains("exg") }.map { x in
                [x.first("ex")?.text, x.first("trans")?.text].compactMap { $0 }.joined(separator: "  →  ") }
            let ex = examples.first ?? ""
            // 앞에 붙는 문형 표시([run/run＋【부사】])와 뒤에 붙는 [어법]을 떼어 낸다.
            if let r = m.range(of: #"^\[[^\]]*＋[^\]]*\]\s*"#, options: .regularExpression), m[r].contains("＋") {
                notes.insert(clean(String(m[r])), at: 0); m.removeSubrange(r)
            }
            // 어원과 활용형 {dis (따로따로)＋tribuere（주다） } (-ut·ed, -ut·ing)은 뜻이 아니다.
            if let r = m.range(of: #"^[^{}]{0,20}\{[^}]*\}\s*(\([^)]*\))?\s*"#, options: .regularExpression) { notes.insert(clean(String(m[r])), at: 0); m.removeSubrange(r) }
            if let r = m.range(of: "[어법]") { notes.append(String(m[r.lowerBound...])); m = clean(String(m[..<r.lowerBound])) }
            if m.hasPrefix("["), m.hasSuffix("]"), !m.dropLast().contains("]") { m = "" }
            // 뜻풀이 없이 예문으로만 설명하는 항목은 그 예문을 뜻으로 쓴다.
            if m.isEmpty, e.classes.contains("semb"), e.all("semb", skip: Self.sub).isEmpty { m = ex }
            let own = m.isEmpty ? [] : [Sense(pos: pos, meaning: m, example: ex == m ? "" : ex, note: notes.joined(separator: "\n"), examples: examples, sound: sound)]
            return own + e.all("semb", skip: Self.sub).flatMap { senses($0, pos, sound) }
        }
        if isPhrase { return senses(root, root.first("gr")?.text.trimmingCharacters(in: CharacterSet(charactersIn: "『』")) ?? "") }
        return root.all("gramb", skip: Self.sub).flatMap { senses($0, $0.first("ps")?.text ?? "", Self.sound($0)) }
    }

    /// 옥스퍼드 계열 사전의 품사별 묶음
    private var groups: [(pos: String, node: XMLElement)] {
        isPhrase ? [("phrase", root)] : root.all("se1", skip: Self.sub).map { ($0.first("pos")?.text ?? "", $0) }
    }

    /// 영영·국어사전처럼 문장으로 풀이한 사전
    private func definitions(all everything: Bool = false) -> [Sense] {
        groups.flatMap { g -> [Sense] in
            let all = g.node.all("msDict", skip: Self.sub), main = all.filter { !$0.classes.contains("t_subsense") }
            // "can의 과거형"처럼 참조뿐인 항목은 하위 뜻까지 보여 준다.
            let list = !everything && main.contains { $0.first("df") != nil } ? main : all
            let sound = Self.sound(g.node)
            return list.compactMap { s in
                var m = s.first("df")?.text ?? ""
                if m.isEmpty, let ref = s.first("xrg") {
                    let number = ref.all("ty_hom").first?.stringValue ?? ""
                    m = clean(number.isEmpty ? ref.text : (ref.stringValue ?? "").replacingOccurrences(of: number, with: " "))
                }
                guard !m.isEmpty else { return nil }
                let form = s.first("fg", skip: ["eg"]).map { $0.text + " " } ?? ""
                return Sense(pos: g.pos, meaning: form + m, example: example(s), examples: everything ? s.all("ex").map(\.text) : [], sound: sound)
            }
        }
    }

    /// "☞창(窓)", "＝늘."처럼 풀이 없이 넘기는 항목의 번호와 이름
    var reference: (id: String, title: String)? {
        guard let a = (try? root.first("xrg")?.nodes(forXPath: ".//*[local-name()='a']"))?.first as? XMLElement, let title = a.attribute(forName: "title")?.stringValue,
              let id = a.attribute(forName: "href")?.stringValue?.split(separator: ":").dropFirst(2).first else { return nil }
        return (String(id), title)
    }

    /// 한영 항목의 영어 대역어를 하나씩 나눈다. 〔별안간〕 같은 구분은 다음 구분이 나올 때까지 이어진다.
    var candidates: [Candidate] {
        root.all("gramb", skip: Self.sub).flatMap { $0.all("semb", skip: Self.sub) }.flatMap { s -> [Candidate] in
            let examples = s.elements.filter { $0.classes.contains("exg") }.map { [$0.first("ex")?.text, $0.first("trans")?.text].compactMap { $0 }.joined(separator: "  →  ") }
            var label = ""
            return s.all("trg", skip: Self.sub.union(["exg"])).compactMap { t in
                let marks = t.elements.filter { !$0.classes.isDisjoint(with: ["oup_label", "fld"]) }.map(\.text).joined()
                if !marks.isEmpty { label = marks }
                let raw = t.all("trans").map { $0.stringValue ?? "" }.joined(separator: " "), (word, hint) = englishWord(raw)
                return word.isEmpty ? nil : Candidate(word: word, label: label + hint, hanja: hanja, examples: examples,
                                                        isNoun: raw.range(of: #"^\s*\(?(an?|the)\b"#, options: .regularExpression) != nil)
            }
        }
    }

    // MARK: 일본어 사전

    var isJapanese: Bool { title.range(of: #"[\p{Han}\p{Hiragana}\p{Katakana}]"#, options: .regularExpression) != nil }
    /// 표제어의 가나 표기. 표제어가 이미 가나이면 비운다.
    var reading: String { let r = root.first("hw")?.text ?? ""; return r == title ? "" : r }

    /// 영일 항목의 대표 일본어를 앞뜻부터 뽑는다. 굵게 적은 말을 쓰고, 없으면 뜻풀이를 나눠 쓴다.
    /// fits: 찾는 말과 품사가 맞는지 (용언이면 동사와 형용사, 아니면 명사)
    func japanese(verb: Bool) -> [(word: String, isCore: Bool, fits: Bool)] {
        let groups = root.all("gramb", skip: Self.sub).map { g -> (XMLElement, Bool) in
            let ps = g.first("ps")?.text ?? ""
            return (g, verb ? ps.contains("動詞") || ps.contains("形容詞") : ps.contains("名詞") && !ps.contains("代名詞"))
        }
        func bold(_ e: XMLElement) -> [XMLElement] { e.elements.flatMap { $0.classes.isDisjoint(with: ["t", "bold"]) ? bold($0) : [$0] } }
        func words(_ onlyBold: Bool) -> [(word: String, isCore: Bool, fits: Bool)] {
            (groups.filter(\.1) + groups.filter { !$0.1 }).flatMap { g, fits in
                g.all("semb", skip: Self.sub).prefix(4).flatMap { $0.all("trg", skip: Self.sub.union(["exg"])) }.flatMap { $0.all("trans") }.flatMap { t in
                    onlyBold ? bold(t).map { ($0.text, $0.classes.contains("t")) } : t.text.split { ",;".contains($0) }.map { (String($0), false) }
                }.map { word, core in
                    // …を食べる → 食べる
                    (clean(word.replacingOccurrences(of: #"（[^）]*）|[(\[〈〖【][^)\]〉〗】]*[)\]〉〗】]|^\s*[…A-Z]*[をがにとで]?(?=.)"#, with: "", options: .regularExpression)), core, fits)
                }
            }.filter { !$0.word.isEmpty }
        }
        let main = words(true)
        return main.isEmpty ? words(false) : main
    }

    /// 일영 항목의 영어 대역어 (예문과 발음 제외)
    var englishWords: [String] {
        func text(_ n: XMLNode) -> String {
            guard let e = n as? XMLElement else { return n.stringValue ?? "" }
            return e.classes.isDisjoint(with: ["pr", "grnote", "tgr"]) ? (e.children ?? []).map(text).joined() : " "
        }
        var seen = Set<String>()
        return root.all("trans").filter { $0.classes.isDisjoint(with: ["ty_訳文", "ty_用例訳"]) }.flatMap { text($0).split { ";,/.".contains($0) } }.flatMap { s -> [String] in
            let w = key(englishWord(String(s)).word), t = w.split(separator: " ").map(String.init)
            // be grateful → grateful, japanese pear → pear
            return t.count == 2 && (t[0] == "be" || !functionWords.contains(t[0])) ? [w, t[1]] : [w]
        }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    // MARK: 옥스퍼드 두 언어 사전

    /// 두 언어 사전에서 영어 쪽 항목인지
    var isFromEnglish: Bool { id.hasPrefix("e_") }
    /// 명사의 성: 남성 n.m., 여성 n.f.
    var gender: String {
        let ps = root.first("ps")?.text ?? ""
        guard ps.contains("noun") else { return "" }
        return ps.contains("masculine") ? ps.contains("feminine") ? "n.m./f." : "n.m." : ps.contains("feminine") ? "n.f." : ""
    }

    /// 뜻마다 맨 앞에 세운 대역어. 예문의 번역은 빼지만, 예문 자리에 있어도 사전이 대표 뜻으로 표시한 것은 넣는다.
    private func mainWords(_ e: XMLElement, inExample: Bool = false) -> [(text: String, gender: String, isCore: Bool)] {
        e.elements.flatMap { c -> [(text: String, gender: String, isCore: Bool)] in
            guard c.classes.contains("trans") else { return c.classes.isDisjoint(with: Self.sub) ? mainWords(c, inExample: inExample || c.classes.contains("exg")) : [] }
            let isCore = c.attribute(forName: "d:def") != nil
            guard isCore || !inExample else { return [] }
            // beau/ belle처럼 성에 따라 바뀌는 말은 첫 모양만 쓰고, 성 표시(f)는 뺀다.
            let node = c.first("tfrm") ?? c, s = (node.children ?? []).filter { ($0 as? XMLElement)?.classes.isDisjoint(with: ["tgr", "gp", "lev", "reg"]) != false }.map { $0.stringValue ?? "" }.joined()
            let mark = c.first("tgr")?.text ?? "", gender = ["m": "n.m.", "f": "n.f.", "mf": "n.m./f.", "mpl": "n.m.pl.", "fpl": "n.f.pl."][mark.replacingOccurrences(of: " ", with: "")] ?? ""
            return s.split { ",;/".contains($0) }.map { (clean($0.replacingOccurrences(of: #"\([^)]*\)|\[[^\]]*\]"#, with: "", options: .regularExpression)), gender, isCore) }.filter { !$0.0.isEmpty }
        }
    }

    /// 영어 항목의 대표 대역어. fits: 찾는 말과 품사가 맞는지 (용언이면 동사와 형용사, 아니면 명사)
    func european(verb: Bool) -> [(word: String, gender: String, isCore: Bool, fits: Bool)] {
        let groups = root.all("gramb", skip: Self.sub).map { g -> (XMLElement, Bool) in
            let ps = g.first("ps")?.text ?? ""
            return (g, verb ? ps.contains("verb") && !ps.contains("adverb") || ps.contains("adjective") : ps.contains("noun") && !ps.contains("pronoun"))
        }
        return (groups.filter(\.1) + groups.filter { !$0.1 }).flatMap { g, fits in g.all("semb", skip: Self.sub).prefix(4).flatMap { mainWords($0) }.map { ($0.text, $0.gender, $0.isCore, fits) } }
    }

    /// 그 언어 항목의 영어 대역어: to eat → eat, a lie → lie
    var mainEnglish: [String] {
        var seen = Set<String>()
        return mainWords(root).map { key($0.text).replacingOccurrences(of: #"^(to|an?|the) (?=\S)"#, with: "", options: .regularExpression) }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    private var synonyms: [Sense] {
        groups.flatMap { g in
            g.node.all("msThes", skip: Self.sub).compactMap { s -> Sense? in
                let words = s.all("synList").flatMap { $0.all("syn") }.map(\.text)
                return words.isEmpty ? nil : Sense(pos: g.pos, meaning: words.joined(separator: ", "), example: example(s))
            }
        }
    }

    /// 유의어사전의 Word Toolkit: 비슷한 단어마다 함께 자주 쓰는 말. 첫 줄이 단어, 아래가 짝이 되는 말이다.
    var toolkit: [[String]] {
        guard let box = root.first("t_toolkit"), let rows = try? box.nodes(forXPath: ".//*[local-name()='tr']") else { return [] }
        return rows.compactMap { ($0 as? XMLElement)?.elements.map(\.text) }
    }

    /// 유의어사전의 Choose the Right Word: 비슷한 단어의 차이 설명. "See refuse"처럼 다른 단어로 넘기면 see에 담는다.
    var rightWord: (heading: String, text: String, see: String?)? {
        guard let box = root.first("t_rightWord"), let body = box.first("feature-body") else { return nil }
        let heading = body.first("heading")?.text ?? "", items = body.all("item").map(\.text)
        let text = items.isEmpty ? clean(body.elements.filter { !$0.classes.contains("heading") }.map { $0.stringValue ?? "" }.joined(separator: " ")) : items.joined(separator: "\n")
        let link = (try? body.nodes(forXPath: ".//*[local-name()='a']/@title"))?.first?.stringValue
        return (heading, text, text.hasPrefix("See ") && text.count < 60 ? link : nil)
    }

    private func example(_ s: XMLElement) -> String { (s.first("eg")?.first("ex")?.text ?? "").replacingOccurrences(of: "∼", with: title) }
}

/// 뜻풀이에서 괄호 설명과 뒤에 붙은 유의어·참고 설명을 뺀다.
func plain(_ s: String) -> String {
    clean(s.replacingOccurrences(of: #"《[^》]*》|（[^）]*）|〈[^〉]*〉|〔[^〕]*〕|\[[^\]]*\]|\([^()]*\)|([※▶【]|\bcf\.|\d\. ).*"#, with: "", options: .regularExpression))
        .trimmingCharacters(in: CharacterSet(charactersIn: " .;,"))
}

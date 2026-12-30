import Foundation

struct Note: Codable, Identifiable, Equatable {
    var id = UUID()
    var words: [String]
    var meaning = "", example = "", memo = ""
    var createdAt = Note.stamp(), updatedAt = Note.stamp()
    var savedCount = 1          // 같은 단어를 다시 저장한 횟수. 자주 잊는 단어를 알 수 있다.
    var origins: [String: String]? = nil   // 철자만으로는 영어와 구별되지 않는 단어(소문자)의 언어: ["pain": "fr"]
    var savedAt: Date? = nil    // 마지막으로 저장한 때. 목록의 순서를 정한다. 이전 버전이 쓴 단어에는 없다.
    var trashedAt: Date? = nil  // 지운 단어도 파일에는 남겨 되돌릴 수 있게 한다.

    var languages: [String: Foreign] { (origins ?? [:]).compactMapValues(Foreign.init) }
    var order: Date { savedAt ?? createdAt }
    var title: String { words.joined(separator: " ↔ ") }

    /// 파일에는 초까지만 적힌다. 고칠 때마다 1초 이상 뒤가 되게 해, 다른 Mac과 합칠 때 순서가 뒤바뀌지 않게 한다.
    static func stamp(after old: Date = .distantPast) -> Date { max(Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down)), old + 1) }

    /// 같은 초에 고쳤으면 내용으로 정한다. 어느 Mac에서 비교해도 결과가 같아야 한다.
    func isNewer(than o: Note) -> Bool {
        func key(_ n: Note) -> String { (n.words + [n.meaning, n.example, n.memo, n.trashedAt == nil ? "" : "trash", String(n.order.timeIntervalSince1970), String(n.savedCount)]).joined(separator: "\u{1F}") }
        return updatedAt == o.updatedAt ? key(self) > key(o) : updatedAt > o.updatedAt
    }
}

/// 단어의 언어. 글자를 보고 정하고, 프랑스어처럼 글자가 영어와 같으면 저장할 때 적어 둔 언어를 쓴다. 비교처럼 단어가 여럿이면 첫 단어를 따른다.
enum WordLanguage: CaseIterable {
    case english, korean, japanese, chinese, french, other

    init(_ word: String) {
        func has(_ p: String) -> Bool { word.range(of: p, options: .regularExpression) != nil }
        self = has(#"\p{Hangul}"#) ? .korean : has(#"[\p{Hiragana}\p{Katakana}]"#) ? .japanese : has(#"\p{Han}"#) ? .chinese : has(#"\p{Latin}"#) ? .english : .other
    }
    init(_ note: Note) {
        let word = note.words.first ?? ""
        self = note.languages[word.lowercased()] == .fr ? .french : WordLanguage(word)
    }
    var name: String {
        switch self { case .french: Foreign.fr.name; case .english: loc("영어"); case .korean: loc("한국어"); case .japanese: loc("일본어"); case .chinese: loc("중국어"); case .other: loc("기타") }
    }
    /// 단어가 있는 언어만, 정해진 순서로
    static func groups(_ notes: [Note]) -> [(language: WordLanguage, notes: [Note])] {
        let by = Dictionary(grouping: notes) { WordLanguage($0) }
        return allCases.compactMap { l in by[l].map { (l, $0) } }
    }
}

extension Foreign { var name: String { switch self { case .ja: loc("일본어"); case .fr: loc("프랑스어") } } }

/// 단어장. 읽을 수 있는 JSON 파일 하나에 저장하고, 하루에 한 번 이전 상태를 Backups에 남긴다.
@MainActor final class Notebook: ObservableObject {
    @Published private(set) var notes: [Note] = []
    @Published private(set) var problem: String?
    let file: URL
    var onSave: () -> Void = {}
    private let backups: URL

    init(folder: URL) {
        file = folder.appendingPathComponent("vocabulary.json")
        backups = folder.appendingPathComponent("Backups")
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do { notes = Self.sorted(try Self.decode(Data(contentsOf: file))) } catch {
            // 읽지 못한 파일을 덮어쓰면 단어장을 잃는다. 고칠 때까지 저장을 막는다.
            problem = loc("단어장 파일을 읽지 못해 저장을 멈췄습니다. 원본은 그대로 있습니다: %@", file.path)
        }
    }

    var active: [Note] { notes.filter { $0.trashedAt == nil } }
    var trashed: [Note] { notes.filter { $0.trashedAt != nil } }

    func contains(_ words: [String]) -> Bool { active.contains { Self.same($0.words, words) } }

    /// 이미 있는 단어이면 맨 위로 올리고, 비어 있는 칸만 채운다. 써 둔 메모는 바꾸지 않는다.
    @discardableResult func add(words: [String], meaning: String, example: String = "", memo: String = "", origins: [String: Foreign] = [:]) -> UUID? {
        guard problem == nil, !words.isEmpty else { return nil }
        var note = Note(words: words, meaning: meaning, example: example, memo: memo)
        if let i = notes.firstIndex(where: { Self.same($0.words, words) }) {
            note = notes.remove(at: i)
            if note.trashedAt == nil { note.savedCount += 1 }
            (note.trashedAt, note.updatedAt) = (nil, Note.stamp(after: note.updatedAt))
            if note.meaning.isEmpty { note.meaning = meaning }
            if note.example.isEmpty { note.example = example }
            if note.memo.isEmpty { note.memo = memo }
        }
        if !origins.isEmpty { note.origins = origins.mapValues(\.rawValue) }
        note.savedAt = Note.stamp(after: notes.first?.order ?? .distantPast)   // 같은 초에 여럿을 저장해도 순서가 남게 한다.
        notes.insert(note, at: 0)
        save()
        return note.id
    }

    /// 단어장에서 뺀다. 휴지통에 남으므로 다시 저장하면 뜻과 메모가 그대로 돌아온다. 단어장에 없으면 false.
    @discardableResult func remove(words: [String]) -> Bool {
        let ids = active.filter { Self.same($0.words, words) }.map(\.id)
        guard problem == nil, !ids.isEmpty else { return false }
        setTrashed(ids, true)
        return true
    }

    /// 고친 글만 저장한다. 화면이 들고 있던 예전 상태로 휴지통 여부나 저장 횟수를 덮어쓰지 않는다.
    func update(_ note: Note) {
        guard let i = notes.firstIndex(where: { $0.id == note.id }), (notes[i].meaning, notes[i].example, notes[i].memo) != (note.meaning, note.example, note.memo) else { return }
        (notes[i].meaning, notes[i].example, notes[i].memo, notes[i].updatedAt) = (note.meaning, note.example, note.memo, Note.stamp(after: notes[i].updatedAt))
        save()
    }

    func setTrashed(_ id: UUID, _ trashed: Bool) { setTrashed([id], trashed) }
    func setTrashed(_ ids: [UUID], _ trashed: Bool) {
        for i in notes.indices where ids.contains(notes[i].id) { (notes[i].trashedAt, notes[i].updatedAt) = (trashed ? Note.stamp() : nil, Note.stamp(after: notes[i].updatedAt)) }
        save()
    }

    /// 다른 Mac의 단어장을 합친다. 같은 단어이면 나중에 고친 쪽을 따르고, 따로 적은 메모는 둘 다 남긴다.
    func merge(_ others: [Note]) {
        guard problem == nil else { return }
        let before = notes
        for r in others {
            guard let i = notes.firstIndex(where: { $0.id == r.id }) ?? notes.firstIndex(where: { Self.same($0.words, r.words) }) else {
                notes.append(r)
                continue
            }
            let l = notes[i], isNewer = r.isNewer(than: l)
            if l.id == r.id { if isNewer { notes[i] = r }; continue }
            // 두 Mac에서 따로 저장한 같은 단어: 두 Mac이 같은 결과에 이르도록 번호와 날짜를 맞춘다.
            var new = isNewer ? r : l
            let old = isNewer ? l : r
            new.id = [l.id, r.id].min { $0.uuidString < $1.uuidString }!
            (new.createdAt, new.savedCount) = (min(l.createdAt, r.createdAt), max(l.savedCount, r.savedCount))
            if l.savedAt != nil || r.savedAt != nil { new.savedAt = max(l.order, r.order) }
            if new.meaning.isEmpty { new.meaning = old.meaning }
            if new.example.isEmpty { new.example = old.example }
            if old.memo.contains(new.memo) { new.memo = old.memo } else if !new.memo.contains(old.memo) { new.memo += "\n" + old.memo }
            notes[i] = new
        }
        notes = Self.sorted(notes)
        if notes != before { save() }
    }

    func backUp(as name: String) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: file.path) else { return }
        try fm.createDirectory(at: backups, withIntermediateDirectories: true)
        let copy = backups.appendingPathComponent("vocabulary-\(name)-\(Int(Date().timeIntervalSince1970)).json")
        if !fm.fileExists(atPath: copy.path) { try fm.copyItem(at: file, to: copy) }
    }

    var csv: String {
        // 표 계산 앱은 =, +, -, @로 시작하는 칸을 수식으로 실행한다. 밖에서 들어온 글도 저장될 수 있으므로 앞에 탭을 넣어 글로 읽게 한다.
        func cell(_ s: String) -> String { "\"" + (s.first.map { "=+-@＝＋－＠\t\r\n\r\n".contains($0) } == true ? "\t" : "") + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        let day = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
        return "\u{FEFF}" + loc("단어,뜻,예문,메모,저장한 날짜") + "\n" + active.map { [$0.title, $0.meaning, $0.example, $0.memo, $0.createdAt.formatted(day)].map(cell).joined(separator: ",") }.joined(separator: "\n") + "\n"
    }

    private func save() {
        guard problem == nil else { return }
        do {
            let fm = FileManager.default
            try fm.createDirectory(at: backups, withIntermediateDirectories: true)
            let today = backups.appendingPathComponent("vocabulary-\(Date().formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())).json")
            if fm.fileExists(atPath: file.path), !fm.fileExists(atPath: today.path) { try fm.copyItem(at: file, to: today) }
            try Self.encode(notes).write(to: file, options: .atomic)
            onSave()
        } catch { problem = loc("단어장을 저장하지 못했습니다: %@", error.localizedDescription) }
    }

    /// 나중에 저장한 단어가 위로. 단어에 적힌 값만으로 정해 어느 Mac에서나 같은 순서가 되게 한다.
    private static func sorted(_ notes: [Note]) -> [Note] { notes.sorted { ($0.order, $0.id.uuidString) > ($1.order, $1.id.uuidString) } }
    private static func same(_ a: [String], _ b: [String]) -> Bool { Set(a.map { $0.lowercased() }) == Set(b.map { $0.lowercased() }) }
    nonisolated static func encode(_ notes: [Note]) throws -> Data { try encoder.encode(notes) }
    nonisolated static func decode(_ data: Data) throws -> [Note] { try decoder.decode([Note].self, from: data) }
    nonisolated(unsafe) private static let encoder: JSONEncoder = { let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]; e.dateEncodingStrategy = .iso8601; return e }()
    nonisolated(unsafe) private static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()
}

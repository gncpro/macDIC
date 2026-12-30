// 단어장, 입력 해석, 단축키, 번역 시험: ./build.sh test
import AppKit
import Carbon

var failed = false
func check(_ ok: Bool, _ name: String) { print(ok ? "통과" : "실패", name); if !ok { failed = true } }

@MainActor func run() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("nb-\(UUID())")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let n = Notebook(folder: dir)
    let id = n.add(words: ["modest"], meaning: "뜻1", example: "ex")!
    n.add(words: ["humble", "modest"], meaning: "비교", memo: "차이, \"따옴표\"\n줄바꿈")
    check(n.active.count == 2, "단어와 비교를 따로 저장")
    var m = n.notes.first { $0.id == id }!; m.memo = "내 메모"; n.update(m)
    n.add(words: ["Modest"], meaning: "뜻2")
    let again = n.notes[0]
    check(again.id == id && again.savedCount == 2 && again.memo == "내 메모" && again.meaning == "뜻1", "다시 저장해도 메모와 뜻 유지, 횟수 증가")
    n.setTrashed(id, true); check(n.active.count == 1 && n.trashed.count == 1, "휴지통")
    check(Notebook(folder: dir).trashed.first?.memo == "내 메모", "다시 열어도 휴지통 내용 유지")
    var open = m; open.memo = "닫기 직전 메모"; n.update(open)   // 상세 화면은 옮기기 전 내용을 들고 있다가 닫힐 때 저장한다.
    check(n.trashed.first?.memo == "닫기 직전 메모" && n.active.count == 1, "휴지통으로 옮긴 뒤 상세 화면이 닫혀도 되돌아오지 않음")
    open.memo = "내 메모"; n.update(open)
    n.setTrashed(id, false); check(n.active.count == 2, "되돌리기")
    check(n.remove(words: ["MODEST"]) && n.active.map(\.words) == [["humble", "modest"]] && !n.remove(words: ["modest"]), "책갈피로 그 단어만 빼기, 비교는 그대로")
    n.add(words: ["modest"], meaning: "새 뜻"); let back = n.notes[0]
    check(back.id == id && back.memo == "내 메모" && back.meaning == "뜻1" && back.savedCount == 2 && n.trashed.isEmpty, "다시 누르면 메모까지 그대로 돌아옴")
    check(n.remove(words: ["modest", "humble"]) && n.active.map(\.words) == [["modest"]], "비교만 빼기"); n.add(words: ["humble", "modest"], meaning: "")
    let all = n.active.map(\.id)
    n.setTrashed(all, true); check(n.active.isEmpty && n.trashed.count == 2, "모두 휴지통으로")
    n.setTrashed(all, false); check(n.active.count == 2 && n.trashed.isEmpty, "모두 되돌리기")
    check(n.csv.contains("\"차이, \"\"따옴표\"\"\n줄바꿈\""), "CSV 따옴표 처리")
    let risky = Notebook(folder: dir.appendingPathComponent("csv")); risky.add(words: ["=1+2"], meaning: "+3", example: "\r\n@x", memo: "a\",=1"); risky.add(words: ["-able"], meaning: "a-b", example: "＝1")
    check(risky.csv.contains("\"\t=1+2\",\"\t+3\",\"\t\r\n@x\",\"a\"\",=1\"") && risky.csv.contains("\"\t-able\",\"a-b\",\"\t＝1\""), "CSV에서 수식으로 실행될 글 막기")
    try Data("깨진 파일".utf8).write(to: n.file)
    let bad = Notebook(folder: dir); bad.add(words: ["x"], meaning: "")
    check(try bad.problem != nil && String(contentsOf: n.file, encoding: .utf8) == "깨진 파일", "읽지 못한 단어장은 덮어쓰지 않음")
    check(try FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("Backups").path).count == 1, "하루 한 번 백업")
    check(wordsToCompare("humble vs modest / big, Big") == ["humble", "modest", "big"], "비교 입력 나누기")
    check(alternatives("fade/melt away") == ["fade away", "melt away"] && alternatives("be lost to view/sight") == ["be lost to view", "be lost to sight"] && alternatives("vanish") == ["vanish"], "유의어 줄임 표기 풀기")

    // Tab 순서
    let order = ["a", "b", "c"]
    check(KeyStops.next(order, from: "a", by: 1) == "b" && KeyStops.next(order, from: "c", by: 1) == "a" && KeyStops.next(order, from: "a", by: -1) == "c", "Tab 순서: 다음, 끝에서 처음으로, 거꾸로")
    check(KeyStops.next(order, from: nil, by: 1) == "a" && KeyStops.next(order, from: "없어진 자리", by: -1) == "c" && KeyStops.next([], from: "a", by: 1) == nil, "Tab 순서: 지금 자리가 없을 때")

    // 단축키
    let suite = "macdic-test-\(UUID())", store = UserDefaults(suiteName: suite)!
    func key(_ code: Int, _ mods: Int) -> HotKey { HotKey(keyCode: UInt32(code), modifiers: UInt32(mods)) }
    let good = key(kVK_F19, controlKey | optionKey | shiftKey)
    check(key(kVK_ANSI_D, controlKey | optionKey).label == "⌃⌥D" && good.label == "⌃⌥⇧F19" && key(kVK_Space, optionKey).label == "⌥Space", "단축키 표기")
    check(key(kVK_ANSI_D, 0).problem != nil && key(kVK_ANSI_D, shiftKey).problem != nil, "보조키 없는 글자 키 거부")
    check(key(kVK_ANSI_C, cmdKey).problem != nil && key(kVK_ANSI_Z, cmdKey | shiftKey).problem != nil, "⌘C 같은 메뉴 단축키 거부")
    check(key(kVK_ANSI_4, cmdKey | shiftKey | controlKey).problem?.contains("macOS") == true, "macOS 단축키 거부 (화면 캡처)")
    let hot = HotKeyCenter(defaults: store)
    check(hot.current == nil, "처음에는 단축키 없음")
    check(hot.change(to: good) && hot.current == good, "단축키 등록")
    check(!hot.change(to: key(kVK_ANSI_C, cmdKey)) && hot.current == good && !hot.message.isEmpty, "잘못된 키를 고르면 원래 단축키 유지")
    hot.suspend()
    check(HotKeyCenter(defaults: store).current == good, "다시 실행해도 단축키 유지")
    check(hot.change(to: nil) && store.data(forKey: "openHotKey") == nil, "단축키 지우기")
    store.removePersistentDomain(forName: suite)

    // 검색창 키보드: 실제 키보드는 건드리지 않고 가짜로 시험한다.
    var now = "Korean", changes: [String] = [], system: String? = nil, asked = 0
    let boards = UserDefaults(suiteName: suite)!
    func forced() -> ForcedKeyboard { ForcedKeyboard(defaults: boards, findEnglish: { asked += 1; return system }, current: { now }, select: { now = $0; changes.append($0) }) }
    var k = forced(); k.begin(); k.end(); check(k.id == ForcedKeyboard.none && changes.isEmpty, "영어 키보드가 없으면 바꾸지 않음")
    system = "British"; asked = 0; k = forced(); check(k.id == "British" && asked == 1, "첫 실행에 시스템의 영어 키보드를 저장")
    system = "Dvorak"; for _ in 0..<3 { k.begin(); k.end() }; k = forced(); k.begin(); check(now == "British" && asked == 1, "그 뒤로는 다시 찾지 않음"); k.end()
    k.id = ForcedKeyboard.none; changes = []; k = forced(); k.begin(); k.end(); check(changes.isEmpty && asked == 1, "바꾸지 않음을 고르면 다시 실행해도 유지")
    k.id = "ABC"; k.begin(); check(now == "ABC", "열 때 정한 키보드로")
    k.end(); check(now == "Korean", "닫으면 원래 키보드로")
    k.begin(); now = "Korean"; k.end(); check(now == "Korean", "창 안에서 바꿔도 닫으면 원래대로")
    now = "French"; k.begin(); k.isHandedOver = true; now = "Korean"; k.resume(); check(now == "ABC" && !k.isHandedOver, "비교 창에서 돌아오면 다시 정한 키보드로")
    k.end(); check(now == "French", "그 뒤에 닫으면 처음 키보드로"); k.resume(); check(now == "ABC", "이미 되돌린 뒤에 돌아와도 정한 키보드로"); k.end(); now = "Korean"
    now = "ABC"; changes = []; k.begin(); now = "Korean"; k.end(); check(now == "ABC" && changes == ["ABC"], "영문으로 쓰던 중이면 영문으로 되돌림")
    now = "Korean"; changes = []; k.begin(); k.isHandedOver = true; check(now == "ABC", "비교 창으로 넘어가는 동안 키보드 유지")
    k.end(); check(now == "Korean" && !k.isHandedOver, "앱을 떠나면 원래 키보드로")
    now = "ABC"; changes = []; k.end(); k.begin(); k.begin(); k.end(); check(changes.isEmpty, "두 번 열고 닫혀도 문제없음")
    check(forced().id == "ABC", "다시 실행해도 유지")
    check(Keyboard.available.contains { $0.id == Keyboard.current }, "켜 둔 키보드 목록 \(Keyboard.available.map(\.name))")
    boards.removePersistentDomain(forName: suite)

    // 언어별로 나누기
    check(["modest", "가르다", "分ける", "漢字", "café", "123", "lots of"].map(WordLanguage.init) == [.english, .korean, .japanese, .chinese, .english, .other, .english], "단어의 언어 판단")
    let mixed = [["나누다"], ["humble", "modest"], ["stray"], ["가르다", "split"]].map { Note(words: $0) }, sorted = WordLanguage.groups(mixed)
    check(sorted.map(\.language) == [.english, .korean] && sorted.map { $0.notes.map(\.title) } == [["humble ↔ modest", "stray"], ["나누다", "가르다 ↔ split"]], "언어별 묶음과 순서")

    // 다른 Mac과 공유: 두 Mac과 공유 폴더를 흉내 낸다.
    let drive = dir.appendingPathComponent("drive"), cloud = dir.appendingPathComponent("cloud"); try FileManager.default.createDirectory(at: drive, withIntermediateDirectories: true); try FileManager.default.createDirectory(at: cloud, withIntermediateDirectories: true)
    func mac(_ name: String, machine: String? = nil, on: @escaping () -> Bool = { true }) throws -> (Notebook, WordShare, UserDefaults) {
        let f = dir.appendingPathComponent(name); try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        let d = UserDefaults(suiteName: suite + name)!, b = Notebook(folder: f); return (b, WordShare(notebook: b, defaults: d, drive: drive, isDriveOn: on, machine: machine ?? name), d)
    }
    let (a, shareA, da) = try mac("A"), (b, shareB, db) = try mac("B")
    a.add(words: ["alpha"], meaning: "뜻 A"); a.add(words: ["same"], meaning: "", memo: "A 메모"); b.add(words: ["beta"], meaning: "뜻 B"); b.add(words: ["Same"], meaning: "뜻", memo: "B 메모")
    func wait(_ body: @escaping @MainActor () async -> Void) { var done = false; Task { @MainActor in await body(); done = true }; while !done { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) } }
    func syncAll() { wait { for _ in 0..<3 { await shareA.sync(); await shareB.sync() } } }
    func view(_ n: Notebook) -> [String] { n.notes.map { "\($0.id) \($0.words) \($0.meaning) \($0.memo) \($0.trashedAt != nil)" }.sorted() }
    wait { await shareA.use(cloud); await shareB.use(cloud) }; syncAll()
    check(view(a) == view(b) && a.notes.count == 3, "두 Mac의 단어장이 같아짐")
    let s1 = a.notes.first { $0.words[0].lowercased() == "same" }!
    check(s1.memo.contains("A 메모") && s1.memo.contains("B 메모") && s1.meaning == "뜻", "같은 단어는 하나로, 메모는 둘 다 남김")
    var edit = b.notes.first { $0.words == ["alpha"] }!; edit.memo = "B에서 고침"; b.update(edit); syncAll()
    check(a.notes.first { $0.words == ["alpha"] }?.memo == "B에서 고침", "나중에 고친 내용이 전해짐")
    a.setTrashed(a.notes.first { $0.words == ["beta"] }!.id, true); syncAll()
    check(b.trashed.map(\.words) == [["beta"]] && view(a) == view(b), "휴지통으로 옮긴 것도 전해짐")
    let files = try FileManager.default.contentsOfDirectory(at: cloud.appendingPathComponent("macDIC"), includingPropertiesForKeys: nil)
    check(files.count == 2, "Mac마다 파일 하나")
    // 순서: 나중에 저장한 단어가 위로 오고, 어느 Mac에서나 같다.
    func list(_ n: Notebook) -> [String] { n.notes.map { $0.words.joined(separator: ",").lowercased() } }
    check(list(a) == list(b), "두 Mac의 순서가 같음 \(list(a))")
    b.add(words: ["alpha"], meaning: ""); syncAll(); check(list(a).first == "alpha" && list(a) == list(b), "한 Mac에서 다시 저장하면 두 Mac 모두 맨 위로 \(list(a)) \(list(b))")
    var memoOnly = a.notes.last!; memoOnly.memo += " 고침"; a.update(memoOnly); syncAll(); check(list(a).last == memoOnly.words.joined(separator: ",").lowercased() && list(a) == list(b), "메모만 고치면 자리는 그대로")
    let orderAfterReopen = Notebook(folder: dir.appendingPathComponent("A")); check(list(orderAfterReopen) == list(a), "다시 열어도 같은 순서")
    let noSavedAt = try Notebook.decode(Data(#"[{"id":"00000000-0000-0000-0000-000000000001","words":["old"],"meaning":"","example":"","memo":"","createdAt":"2026-12-27T00:00:00Z","updatedAt":"2026-12-27T00:00:00Z","savedCount":1}]"#.utf8))
    check(noSavedAt.first?.savedAt == nil && noSavedAt.first?.order == noSavedAt.first?.createdAt, "이전 버전의 단어도 읽고, 저장한 날짜로 순서를 정함")
    // 두 Mac에서 아무렇게나 고치고 옮겨도 끝에는 늘 같아야 한다.
    var isSame = true
    for round in 0..<12 {
        for (n, name) in [(a, "A"), (b, "B")] {
            n.add(words: ["w\(Int.random(in: 0..<6))"], meaning: "\(name)\(round)", memo: Bool.random() ? "\(name) 메모 \(round)" : "")
            if var x = n.notes.randomElement() { x.memo += "+\(name)\(round)"; n.update(x) }
            if let x = n.notes.randomElement() { n.setTrashed(x.id, Bool.random()) }
        }
        syncAll(); if view(a) != view(b) || list(a) != list(b) || Set(a.notes.map { $0.words[0].lowercased() }).count != a.notes.count { isSame = false }
    }
    check(isSame, "12번 무작위로 고쳐도 늘 같아지고 단어가 겹치지 않음 (\(a.notes.count)개)")
    func stamps() throws -> [Date] { try files.map { try FileManager.default.attributesOfItem(atPath: $0.path)[.modificationDate] as! Date } }
    let first0 = try stamps(); syncAll()
    check(try stamps() == first0, "바뀐 것이 없으면 다시 쓰지 않음")
    for f in files where !(try String(contentsOf: f, encoding: .utf8)).isEmpty { if f.lastPathComponent.contains(da.string(forKey: "deviceID")!) { try Data("깨짐".utf8).write(to: f) } }
    let kept = view(b); wait { await shareB.sync() }; check(view(b) == kept && shareB.problem.isEmpty, "깨진 파일은 건너뜀")
    shareB.stop(); a.add(words: ["gamma"], meaning: ""); syncAll(); check(!b.notes.contains { $0.words == ["gamma"] } && view(b) == kept, "공유를 끄면 이 Mac의 단어장은 그대로")
    check(try FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("B/Backups").path).contains { $0.contains("before-share") }, "합치기 전 단어장 백업")

    // iCloud 동기화 스위치: 진짜 iCloud 대신 시험용 폴더를 쓴다.
    let fm = FileManager.default, home = drive.appendingPathComponent("macDIC"); var isOn = false
    var (c, shareC, dc) = try mac("C", on: { isOn }); c.add(words: ["cloudy"], meaning: "흐린", memo: "C 메모")
    wait { await shareC.setCloud(true) }; check(!shareC.isCloud && !shareC.problem.isEmpty && !fm.fileExists(atPath: home.path), "iCloud Drive가 꺼져 있으면 켜지지 않고 까닭을 알림")
    check(shareC.shownFile == c.file, "맞추지 않을 때 Finder는 이 Mac의 단어장")
    isOn = true; let key = HotKey(keyCode: 2, modifiers: 6144); shareC.settings = { SharedSettings(language: "en", hotKey: key, splitLanguages: true, dictionaries: ["x"]) }
    wait { await shareC.setCloud(true); await shareC.sync() }; let names = try fm.contentsOfDirectory(atPath: home.path).filter { $0.hasSuffix(".json") }.sorted()   // 바꿔 쓰는 순간의 임시 파일은 세지 않는다.
    check(shareC.isCloud && shareC.problem.isEmpty && names.count == 2 && names[0].hasPrefix("macDIC-settings-") && names[1].hasPrefix("macDIC-words-"), "켜면 macDIC 폴더를 만들고 단어장과 설정을 저장")
    check(shareC.shownFile.path == home.appendingPathComponent(names[1]).path && (try? Notebook.decode(Data(contentsOf: shareC.shownFile)))?.map(\.words) == [["cloudy"]], "맞출 때 Finder는 iCloud의 단어장")
    let (e, shareE, _) = try mac("E"); var got: SharedSettings?
    wait { await shareE.setCloud(true); got = await shareE.settingsFromOthers(); await shareE.sync() }
    check(e.active.map(\.words) == [["cloudy"]] && got?.hotKey == key && got?.language == "en" && got?.dictionaries == ["x"], "새 Mac에서 단어장과 설정을 가져옴")
    let mark = try fm.attributesOfItem(atPath: home.appendingPathComponent(names[0]).path)[.modificationDate] as! Date; wait { await shareC.sync() }
    check(try fm.attributesOfItem(atPath: home.appendingPathComponent(names[0]).path)[.modificationDate] as! Date == mark, "바뀌지 않은 설정은 다시 쓰지 않음")
    isOn = false; c.add(words: ["offline"], meaning: ""); wait { await shareC.sync() }; let before = !shareC.problem.isEmpty; isOn = true; wait { await shareC.sync(); await shareE.sync() }
    check(before && shareC.problem.isEmpty && e.active.count == 2, "iCloud가 잠시 꺼져도 이 Mac에 저장하고, 켜지면 이어서 맞춤")
    wait { await shareC.setCloud(false) }; c.add(words: ["local"], meaning: ""); wait { await shareC.sync(); await shareE.sync() }
    check(!shareC.isCloud && shareC.folder == nil && e.active.count == 2 && c.active.count == 3 && fm.fileExists(atPath: home.appendingPathComponent(names[1]).path), "끄면 이 Mac에만 저장, iCloud 파일은 그대로"); check(shareC.shownFile == c.file, "끄면 Finder도 이 Mac의 단어장으로")
    wait { await shareC.setCloud(true); await shareC.sync(); await shareE.sync() }; check(e.active.count == 3, "다시 켜면 그동안의 단어도 맞춤")
    // 이 Mac의 단어장 파일이 없어진 채 다시 열어도 iCloud의 내용이 남아야 한다.
    wait { await shareE.setCloud(false) }; for f in try fm.contentsOfDirectory(at: home, includingPropertiesForKeys: nil) where f.lastPathComponent.contains(UserDefaults(suiteName: suite + "E")!.string(forKey: "deviceID")!) { try fm.moveItem(at: f, to: dir.appendingPathComponent("moved-" + f.lastPathComponent)) }
    try fm.moveItem(at: c.file, to: dir.appendingPathComponent("lost.json")); (c, shareC, dc) = try mac("C"); check(c.notes.isEmpty && shareC.isCloud, "단어장 파일이 없어진 상태"); wait { await shareC.sync() }
    check(c.active.count == 3 && c.active.contains { $0.memo == "C 메모" }, "빈 단어장으로 덮어쓰지 않고 iCloud에서 되찾음")
    let old = dc.string(forKey: "deviceID"); _ = try mac("C"); check(dc.string(forKey: "deviceID") == old, "같은 Mac은 번호 유지"); _ = try mac("C", machine: "새 Mac"); check(dc.string(forKey: "deviceID") != old, "설정을 새 Mac으로 옮기면 번호를 새로 만듦")
    // 접근이 막힌 폴더
    let shut = dir.appendingPathComponent("shut"); try fm.createDirectory(at: shut, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o500]); let (g, shareG, _) = try mac("G")
    wait { await shareG.use(shut) }; g.add(words: ["safe"], meaning: ""); check(shareG.folder == nil && shareG.problem.contains("막았습니다") && g.problem == nil && Notebook(folder: dir.appendingPathComponent("G")).active.count == 1, "접근이 막히면 까닭을 알리고 이 Mac에 계속 저장")
    for n in ["C", "E", "G"] { UserDefaults(suiteName: suite + n)!.removePersistentDomain(forName: suite + n) }
    da.removePersistentDomain(forName: suite + "A"); db.removePersistentDomain(forName: suite + "B")

    // 처음 고를 사전
    let first = dir.appendingPathComponent("first"); var pick = Selection(folder: first)
    try pick.chooseFirst(from: ["com.apple.dictionary.NOAD", "com.apple.dictionary.ODE", "x"]); check(pick.ids == ["com.apple.dictionary.NOAD"], "기본 사전 가운데 내려받은 것만")
    try pick.chooseFirst(from: ["ja-en", "x"]); check(Selection(folder: first).ids == ["ja-en", "x"], "기본 사전이 없으면 내려받은 사전 모두")
    let none = dir.appendingPathComponent("none"); var empty = Selection(folder: none)
    try empty.chooseFirst(from: []); check(empty.ids.isEmpty && Selection(folder: none).ids.contains("com.apple.dictionary.NOAD"), "사전이 없던 Mac도 나중에 내려받으면 기본 사전이 켜짐")

    // 앱을 켠 뒤에 내려받은 사전: 있는 사전을 다른 이름표로 복사해, 켤 때는 없던 사전처럼 넣어 본다.
    if let dicts = Dictionaries(), let real = dicts.files.first(where: { $0.key == thesaurusIDs[0] }) ?? dicts.files.first {
        func copy(_ name: String, _ id: String) throws -> URL {
            let to = dir.appendingPathComponent(name + ".dictionary"), plist = to.appendingPathComponent("Contents/Info.plist")
            try FileManager.default.copyItem(at: URL(fileURLWithPath: real.value), to: to)
            let info = NSMutableDictionary(contentsOf: plist)!; info["CFBundleIdentifier"] = id; info.write(to: plist, atomically: true)
            return to
        }
        // 사전 앱에서 체크를 끈 사전은 파일이 남아 있어도 없는 것으로 본다.
        let sample = dicts.headwords(real.key, prefix: "a", max: 1).first ?? "a", others = dicts.files.keys.filter { $0 != real.key }.sorted()
        dicts.setActive([others.last, real.key, others.first, "없는.사전"].compactMap { $0 })
        check(dicts.available == [others.last, real.key, others.first].compactMap { $0 } && !dicts.entries(real.key, sample).isEmpty, "사전 앱에서 정한 순서대로, 파일이 있는 것만")
        dicts.setActive(others)
        check(!dicts.available.contains(real.key) && dicts.files[real.key] != nil && dicts.entries(real.key, sample).isEmpty && dicts.headwords(real.key, prefix: "a", max: 1).isEmpty, "체크를 끈 사전은 목록과 검색에서 모두 빠짐")
        var both = Selection(folder: dir.appendingPathComponent("both")); try both.choose(Set(dicts.files.keys))
        check(!both.usable(in: dicts).contains(real.key) && both.ids.contains(real.key), "체크를 꺼도 macDIC에서 고른 것은 기억함")
        let sent = try JSONDecoder().decode(Dictionaries.Status.self, from: JSONEncoder().encode(dicts.status)); check(sent.active == others && sent.files == dicts.files, "사전 상태를 새 프로세스에서 받아 옴")
        dicts.setActive([]); check(dicts.available.isEmpty, "모두 끄면 하나도 보이지 않음")
        dicts.setActive(nil); check(Set(dicts.available) == Set(dicts.files.keys), "체크한 목록을 알 수 없으면 내려받은 사전을 모두 씀")

        // macOS 목록에 이름만 있고 아직 받지 않은 사전이 있으면 그것으로 시험한다.
        let id = dicts.notDownloaded.first ?? "test.added.later", first = try copy("First", id)
        let word = dicts.headwords(real.key, prefix: "a", max: 1).first ?? "a", before = dicts.available
        check(!dicts.add(["wrong.id": first.path, "none": "/없는 파일"]) && dicts.available == before, "이름표가 다르거나 없는 사전은 넣지 않음")
        check(dicts.add([id: first.path]) && dicts.available.contains(id) && !dicts.add([id: first.path]) && !dicts.add(dicts.files), "켜 둔 동안 내려받은 사전이 목록에 나타남")
        let found = dicts.entries(id, word)
        check(!found.isEmpty && found.map(\.title) == dicts.entries(real.key, word).map(\.title), "새로 나타난 사전에서 단어 찾기")
        try FileManager.default.moveItem(at: first, to: dir.appendingPathComponent("Removed"))
        check(dicts.available == before && dicts.entries(id, word).isEmpty, "지운 사전은 목록에서 빠짐")
        check(dicts.add([id: try copy("Second", id).path]) && !dicts.entries(id, word).isEmpty, "다른 자리에 다시 내려받은 사전도 찾음")
    }

    // 한국어 → 영어 → 일본어. 일본어 사전을 내려받은 Mac에서만 시험한다.
    if let d = Dictionaries(), d.isAvailable(koID), d.isAvailable(jaID) {
        func ja(_ w: String) -> [String] { foreignWords(.ja, of: w, from: translations(of: w, in: d, english: nil), in: d).map(\.word) }
        check(ja("약속").first == "約束" && ja("사과").contains("林檎") && ja("거짓말").first == "嘘" && ja("먹다").contains("食べる"), "영어를 거쳐 알맞은 일본어 찾기 \(ja("약속")) \(ja("사과"))")
        check(ja("다리").contains("足") && ja("다리").contains("橋") && ja("눈").contains("目") && ja("눈").contains("雪"), "소리만 같은 말도 고루 나옴 \(ja("다리"))")
        check(Search(dicts: d, sources: [koID, jaID]).foreign("약속", [.ja]) { $0 }.first?.title == "約束 (やくそく)" && Search(dicts: d, sources: [koID]).foreign("약속", [.ja]) { $0 }.isEmpty, "일본어 사전을 끄면 나오지 않음")
        let rows = Search(dicts: d, sources: [koID, jaID]).rows("約束")
        check(rows.first?.source == jaID && rows.first?.word == "約束" && inOrder([koID, jaID], for: "promise") == [koID, jaID], "한자로 찾으면 일본어 사전을 먼저 봄")
    }
    // 풀이 없이 다른 항목으로 넘기는 말(창문 ☞ 창)과 용언이 아닌 「-다」(바다)
    if let d = Dictionaries(), d.isAvailable(koID) {
        func en(_ w: String) -> String { translations(of: w, in: d, english: nil).first?.candidate.word ?? "" }
        check(["창문", "과일", "항상"].map(en) == ["window", "fruit", "always"] && !translations(of: "신발", in: d, english: nil).isEmpty, "다른 항목을 보라는 말은 그 항목의 영어를 씀")
        let fr = Foreign.fr
        d.setActive(nil)   // 사전 앱에서 체크하지 않았어도 파일이 있으면 시험한다.
        if d.isAvailable(fr.id) {
            func words(_ w: String) -> [String] { foreignWords(fr, of: w, from: translations(of: w, in: d, english: nil), in: d).map(\.word) }
            check(["약속", "거짓말", "먹다", "물", "바다", "창문", "신발", "형제"].map { words($0).first ?? "" } == ["promesse", "mensonge", "manger", "eau", "mer", "fenêtre", "chaussure", "frère"], "영어를 거쳐 알맞은 프랑스어 찾기")
            check(words("다리").contains("jambe") && words("다리").contains("pont") && words("결혼하다").contains("se marier"), "소리만 같은 말과 대명동사")
            let s = Search(dicts: d, sources: [koID, "com.apple.dictionary.NOAD", fr.id]), both = Search(dicts: d, sources: [koID, jaID, fr.id]).foreign("약속", [.ja, .fr]) { $0 }
            check(s.foreign("빵", [.fr]) { $0 }.first.map { $0.title == "pain (n.m.)" && $0.language == .fr } == true, "명사의 성을 함께 보여 줌")
            check(both.filter { $0.language == .ja }.count <= 3 && both.last?.language == .fr && both.first?.language == .ja, "두 언어면 세 개씩")
            let picked = s.rows("pain", back: ("빵", ["pain"]), in: .fr), typed = s.rows("pain")
            check(picked.first?.title.contains("bread") == true && picked.allSatisfy { $0.kind == .back || $0.source == fr.id } && picked.last?.kind == .back && typed.first?.source == koID && typed.contains { $0.source == "com.apple.dictionary.NOAD" }, "목록에서 고른 pain은 빵, 직접 입력한 pain은 영어 단어")
            check(!s.rows("se marier", in: .fr).isEmpty, "대명동사로도 찾음")
        }
    }
    let frenchBook = Notebook(folder: dir.appendingPathComponent("french")); frenchBook.add(words: ["pain"], meaning: "빵", origins: ["pain": .fr]); frenchBook.add(words: ["bread"], meaning: "빵")
    let reopened = Notebook(folder: dir.appendingPathComponent("french")).active
    check(WordLanguage.groups(reopened).map(\.language) == [.english, .french] && reopened.last?.languages["pain"] == Foreign.fr, "프랑스어 단어는 다시 열어도 프랑스어로 묶임")
    let older = try JSONDecoder().decode(SharedSettings.self, from: Data(#"{"language":"ko","splitLanguages":true,"dictionaries":[]}"#.utf8))
    check(older.koreanToJapanese == nil && older.alsoLanguages == nil && older.splitLanguages, "이전 버전이 저장한 설정도 읽음")

    // 검색창에서 키보드 바꾸기: 켜 둔 순서대로 돌고, 닫으면 처음 키보드로 돌아온다.
    let three = [(id: "en", name: "ABC"), (id: "ko", name: "2-Set"), (id: "ja", name: "Hiragana")]
    let own = UserDefaults(suiteName: "macdic-test-\(UUID())")!
    var using = "ko", list = three
    let switching = ForcedKeyboard(defaults: own, findEnglish: { "en" }, current: { using }, select: { using = $0 }, available: { list })
    switching.begin(); var seen = [using]
    for _ in 0..<3 { switching.next(); seen.append(using) }
    check(seen == ["en", "ko", "ja", "en"] && switching.active == "en" && switching.canSwitch, "검색창에서 키보드 차례로 바꾸기 \(seen)")
    switching.next(); switching.next(); switching.end(); check(using == "ko", "닫으면 처음 키보드로 돌아옴")
    switching.id = ForcedKeyboard.none; switching.begin(); switching.next(); check(using == "ja", "바꾸지 않음을 골라도 단추로는 바꿀 수 있음")
    switching.end(); check(using == "ko", "단추로 바꾼 키보드도 닫으면 되돌림")
    list = [three[1]]; switching.next(); check(using == "ko" && !switching.canSwitch, "키보드가 하나이면 바꾸지 않음")
    list = three + [(id: "fr", name: "French")]; switching.refresh(); switching.next(); switching.next()
    check(using == "fr" && switching.canSwitch && switching.choices.map(\.id) == ["none", "en", "ko", "ja", "fr"], "켜진 동안 더한 키보드도 단추와 설정 목록에 나옴")
    list = [three[0], three[1]]; using = "en"; switching.refresh(); switching.next()
    check(using == "ko" && switching.choices.count == 3 && switching.active == "ko", "지운 키보드는 빠지고 남은 것만 돎")

    // 일본어: 악센트 번호는 발음이 아니고, 가나로만 쓴 말은 소리가 같은 여러 단어를 뜻할 수 있다.
    func sound(_ ph: String) -> String? { Entry(html: "<html><body><entry class=\"entry\" title=\"x\"><span class=\"ph\">\(ph)</span></entry></body></html>")?.pron }
    check(sound("0") == "" && sound("hʌ́mbl") == "hʌ́mbl", "악센트 번호는 발음으로 보이지 않음")
    check(isKana("ほんと") && isKana("コーヒー") && !isKana("本当") && !isKana("정말") && !isKana("really"), "가나로만 쓴 말 구별")

    // 번역: 코드에 쓴 글과 번역 파일이 정확히 맞아야 한다.
    let code = try FileManager.default.contentsOfDirectory(atPath: "src/App").filter { $0.hasSuffix(".swift") }.map { try String(contentsOfFile: "src/App/" + $0, encoding: .utf8) }.joined(separator: "\n")
    let used = Set(code.matches(of: /loc\("((?:[^"\\]|\\.)*)"/).map { String($0.1) })
    let terms = try String(contentsOfFile: "LICENSE.txt", encoding: .utf8), app = try String(contentsOfFile: "app/Info.plist", encoding: .utf8)
    check(terms.hasPrefix("MIT License\n\nCopyright (c) 2026 Yoonseok Jang (General & Company)\n") && app.contains("© 2026 Yoonseok Jang (General &amp; Company)"), "라이선스와 앱의 저작권 표시가 같음")
    check(["SUVerifyUpdateBeforeExtraction", "SURequireSignedFeed", "SURequireFeedBundleIdentifier"].allSatisfy { app.contains("<key>\($0)</key><true/>") } && app.contains("<key>SUAllowsPackageUpdates</key><false/>"), "업데이트 목록과 파일의 서명을 모두 검사")
    check(!app.contains("CFBundleURLTypes") && app.contains(/<key>CFBundleShortVersionString<\/key><string>\d+\.\d+\.\d\d<\/string>/), "다른 앱이 부르는 주소가 없고 버전 형식이 맞음")
    let table = NSDictionary(contentsOfFile: "app/en.lproj/Localizable.strings") as? [String: String] ?? [:]
    let missing = used.subtracting(table.keys).sorted(), unused = Set(table.keys).subtracting(used).sorted()
    check(used.count > 50 && missing.isEmpty && unused.isEmpty, "번역 \(used.count)개 빠짐없음 \(missing) \(unused)")
    func marks(_ s: String) -> [String] { s.matches(of: /%[@d]/).map { String($0.0) } }
    check(table.allSatisfy { marks($0) == marks($1) && $1.range(of: "[가-힣]", options: .regularExpression) == nil }, "번역의 %@ 자리와 언어")
    // 번역 함수를 거치지 않은 한글이 화면에 나오지 않게 한다. (AI에 보내는 글과 언어 이름은 예외)
    let bare = code.split(separator: "\n").filter { !$0.contains(/^\s*\/\//) }.map { $0.replacing(/loc\("(?:[^"\\]|\\.)*"/, with: "").replacing(/\s\/\/ .*$/, with: "") }
        .filter { $0.contains(/"[^"]*[가-힣][^"]*"/) && !$0.contains("isSensitive") && !$0.contains("예: ") && !$0.contains("case .ko:") && !$0.contains("@Guide(") && !$0.contains("(\"한\", .blue)") && !$0.contains("\"ko\": \"한\"") }
    check(bare.isEmpty, "번역 없이 쓴 한글 없음 \(bare)")
    // 발음 기호: 한영사전 표기와 미국 사전의 철자식 표기를 음성이 읽는 기호로
    let ko = ["liːd": "ˈlid", "led": "ˈlɛd", "rikɔ́ːrd": "rɪˈkɔrd", "rékərd": "ˈrɛkərd", "wuːndː": "ˈwund", "wɔ́ːtər": "ˈwɔɾər", "hʌ́mbl": "ˈhʌmbəl", "tʃəːrtʃ": "ˈtʃɜrtʃ", "kəríər": "kəˈrir", "liːd, led": "ˈlid"]
    check(ko.allSatisfy { spokenIPA($0, respelling: false) == $1 }, "발음 기호(한영) \(ko.keys.sorted().map { spokenIPA($0, respelling: false) ?? "없음" })")
    let us = ["lēd": "ˈlid", "led": "ˈlɛd", "rəˈkôrd": "rəˈkɔrd", "ˈrekərd": "ˈrɛkərd", "ˈT͟Hisəl": "ˈðɪsəl", "bās": "ˈbeɪs", "bas": "ˈbæs", "wo͞ond": "ˈwund"]
    check(us.allSatisfy { spokenIPA($0, respelling: true) == $1 }, "발음 기호(미국) \(us.keys.sorted().map { spokenIPA($0, respelling: true) ?? "없음" })")
    check(spokenIPA("학교", respelling: false) == nil && spokenIPA("", respelling: true) == nil && spokenIPA("-", respelling: false) == nil, "읽을 수 없는 발음 기호")
    // 무엇을 읽을지: 활용형은 찾은 그대로, 한글과 다른 언어는 읽지 않음
    let words = Row(kind: .sense, word: "word", source: koID)
    check(words.toSay("words", in: .en) == "words" && words.toSay("word, world", in: .en) == "word" && words.toSay("낱말", in: .en) == "word" && words.toSay("words", in: .ko) == nil, "찾은 그대로 읽기")
    check(Row(kind: .guess, word: "receive").toSay("recieve", in: .en) == "receive" && Row(kind: .korean, word: "proposal", source: koID).toSay("제안", in: .en) == "proposal", "추천 단어와 후보 읽기")
    let korean = Row(kind: .sense, word: "완성도", source: korID), japanese = Row(kind: .korean, word: "謙遜", source: jaID, language: .ja), french = Row(kind: .sense, word: "manger", source: Foreign.fr.id)
    check([korean, japanese, french].allSatisfy { $0.toSay($0.word, in: .en) == nil }, "영어를 고르면 다른 언어는 읽지 않음")
    check(korean.toSay("완성도", in: .ko) == "완성도" && japanese.toSay("겸손", in: .ja) == "謙遜" && french.toSay("manger", in: .fr) == "manger" && Row(kind: .back, word: "겸손").toSay("humility", in: .ko) == nil, "고른 언어 하나만 읽기")
    // 소리 다듬기: 큰 s 소리는 누르고 모음은 그대로 둔다.
    let rate = 22050.0, vowel = (0..<4410).map { Float(0.5 * sin(2 * .pi * 300 * Double($0) / rate)) }, hiss = (0..<4410).map { Float(0.4 * sin(2 * .pi * 6000 * Double($0) / rate)) }
    let soft = Sound.soften(vowel + hiss, rate: rate), loud = { (x: ArraySlice<Float>) in x.map(abs).max() ?? 0 }
    check(soft.count == 8820 && abs(loud(soft[1000..<3400]) - 0.5) < 0.02 && loud(soft[5400..<7800]) < 0.12, "큰 s 소리 줄이기 \(loud(soft[1000..<3400])) \(loud(soft[5400..<7800]))")
    check(Sound.trim([0, 0, 0.5, 0, -0.2, 0.001]) == [0.5, 0, -0.2] && Sound.trim([0, 0]).isEmpty && Sound.wav([0, 1], rate: rate).count == 48, "앞뒤 조용한 부분 떼기, 소리 파일")
    check(SpeechHelper.argument != Dictionaries.listArgument && (try? JSONDecoder().decode(SpeechRequest.self, from: JSONEncoder().encode(SpeechRequest(items: [Spoken(text: "lead", ipa: "ˈlɛd")])))) == SpeechRequest(items: [Spoken(text: "lead", ipa: "ˈlɛd")]), "읽기 요청 주고받기")
    // 업데이트 창에 보일 바뀐 점: 쓰는 언어로, 설치된 버전보다 새로운 것만
    let notes = NSAttributedString(string: "0.4.51\nEnglish\n• New A\n한국어\n• 새 가\n0.4.50\nEnglish\n• New B\n한국어\n• 새 나\n0.4.9\nEnglish\n• Old\n한국어\n• 옛것\n")
    func shown(_ from: String, _ language: String) -> [String]? { ReleaseNotes.trimmed(notes, after: from, language: language)?.string.split(separator: "\n").map(String.init) }
    check(shown("0.4.50", "ko") == ["0.4.51", "• 새 가"] && shown("0.4.50", "en") == ["0.4.51", "• New A"], "바뀐 점: 쓰는 언어로 새 버전만")
    check(shown("0.4.9", "ko") == ["0.4.51", "• 새 가", "0.4.50", "• 새 나"], "건너뛴 버전도 모두, 0.4.9는 0.4.50보다 이전")
    check(shown("0.4.51", "ko") == nil && ReleaseNotes.trimmed(NSAttributedString(string: "Bug fixes"), after: "0.4.50", language: "ko") == nil, "고를 것이 없으면 원래 글 그대로")
    let parts = ReleaseNotes.versions(in: "# Changelog\n\n## 0.4.52\n\n### English\n\n- **A:** new\n- B\n\n### 한국어\n\n- **가:** 새것\n\n## 0.4.50\n\n### English\n\n- Only English\n", language: "ko")
    check(parts.map(\.version) == ["0.4.52"] && parts[0].items == ["**가:** 새것"], "정보 화면의 바뀐 점: 쓰는 언어의 내용이 있는 버전만")
    let log = try String(contentsOfFile: "CHANGELOG.md", encoding: .utf8), version = try String(contentsOfFile: "app/Info.plist", encoding: .utf8).firstMatch(of: /CFBundleShortVersionString<\/key>\s*<string>([^<]+)/).map { String($0.1) } ?? ""
    for l in ["en", "ko"] {
        let all = ReleaseNotes.versions(in: log, language: l)
        check(all.count <= 3 && all.first?.version == version && all[0].items.count <= 3 && all[0].items.allSatisfy { $0.count <= 200 }, "CHANGELOG(\(l)): 지금 버전 \(version)이 맨 앞, 최근 세 버전, 짧은 글 \(all.map { "\($0.version) \($0.items.count)줄" })")
    }
}

try MainActor.assumeIsolated(run)
exit(failed ? 1 : 0)

import AppKit
import SwiftUI

/// 빠른 검색창의 내용. 입력하는 동안 바로 찾는다.
@MainActor final class QuickModel: ObservableObject {
    @Published var text = "" { didSet { if text != oldValue { action = nil; if picked?.word != text { picked = nil }; search() } } }
    @Published private(set) var rows: [Row] = []
    @Published private(set) var isEmptyResult = false
    @Published var selected = 0 { didSet { if selected != oldValue { (expanded, action) = (false, nil) } } }
    @Published private(set) var expanded = false   // 선택한 줄의 전체 내용을 보여 주는지
    let app: AppModel
    @Published private(set) var notice = ""   // 저장했다는 알림. 잠깐 보였다 사라진다.
    @Published private(set) var action: Int?   // Tab으로 고른 아래쪽 단추. 없으면 입력칸과 목록을 쓰는 중이다.
    var barLeft: CGFloat = .infinity   // 단추가 시작하는 자리. 그 왼쪽을 끌면 창이 움직인다.
    var keyboardLeft: CGFloat = .infinity   // 입력칸 오른쪽 키보드 단추가 시작하는 자리
    @Published var maxList: CGFloat = 520   // 화면에 들어가는 목록 높이
    var close: () -> Void = {}, onOpen: (AppModel.Tab) -> Void = { _ in }, onResize: (CGFloat) -> Void = { _ in }
    private var work: Task<Void, Never>?
    private var back: (query: String, words: [String])?   // 방금 본 한→영 목록
    private var picked: (word: String, language: Foreign)?   // 다른 언어의 줄에서 골라 채운 단어
    private var searchedWith: [String] = []
    enum Asking { case no, soon, now }   // soon: 입력이 멈추기를 기다리는 중
    @Published private(set) var asking = Asking.no
    @Published private(set) var canUseAI = false
    private var query = "", suggested: [String: [Row]] = [:]   // 한 번 받은 AI 추천은 다시 묻지 않는다.
    private var settings: [String] { app.selection.ids.sorted() + [Language.code] + app.languages.map(\.rawValue) }

    init(app: AppModel) { self.app = app }

    var current: Row? { rows.indices.contains(selected) ? rows[selected] : nil }

    /// 큰 창에서 돌아올 때는 보던 줄을 그대로 둔다. 그사이 사전이나 언어를 바꿨을 때만 다시 찾는다.
    func refresh() { if settings != searchedWith { search() } }

    func search() {
        work?.cancel()
        asking = .no
        if searchedWith != settings { suggested = [:] }
        searchedWith = settings
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        self.query = query
        guard !query.isEmpty else { (rows, selected, isEmptyResult) = ([], 0, false); return }
        work = Task {
            // 빠르게 입력하는 동안에는 마지막 글자까지 기다린다.
            try? await Task.sleep(for: .milliseconds(70))
            guard !Task.isCancelled else { return }
            let selection = app.selection, back = back, language = picked?.language
            var found = await app.lookup.run { d in Search(dicts: d, sources: selection.usable(in: d)).rows(query, back: back, in: language) } ?? []
            guard !Task.isCancelled else { return }
            if found.isEmpty {
                let s = Spelling(query)
                found = await app.lookup.run { d in Search(dicts: d, sources: selection.usable(in: d)).fallback(query, guesses: s.guesses, misspelled: s.misspelled) } ?? []
                guard !Task.isCancelled else { return }
            }
            let words = found.filter { $0.kind == .korean }.map { $0.word.lowercased() }
            if !words.isEmpty { self.back = (query, words) }
            (rows, selected, isEmptyResult, expanded) = (found, 0, found.isEmpty, false)
            guard isHangul(query) else { return }
            canUseAI = app.checkAI() == nil
            // 한영사전에 없는 말이면 AI가 찾는다. 있는 말은 틀린 답이 섞이지 않게 사용자가 고를 때만 찾는다.
            if let known = suggested[query] { show(known, first: !words.isEmpty) } else if words.isEmpty, Self.canAsk(query) { await fill(query); return }
            let languages = app.languages
            guard !languages.isEmpty else { return }
            let more = await app.lookup.run { d in Search(dicts: d, sources: selection.usable(in: d)).foreign(query, languages) { loc("영어를 거쳐 찾음: %@", $0) } } ?? []
            guard !Task.isCancelled, !more.isEmpty else { return }
            // 첫 화면에 여러 언어가 함께 보이게 영어 다섯 줄(두 언어를 더하면 세 줄) 뒤에 넣는다. 그사이 고른 줄과 펼친 상태는 그대로 둔다.
            let start = rows.prefix { $0.kind == .ai }.count
            insert(more, at: start + min(languages.count > 1 ? 3 : 5, rows.dropFirst(start).prefix { $0.kind == .korean }.count))
        }
    }

    /// 고른 줄과 펼친 상태를 그대로 둔 채 줄을 더한다.
    private func insert(_ more: [Row], at: Int) {
        let (now, open) = (selected, expanded)
        rows.insert(contentsOf: more, at: at)
        if now >= at, now > 0 { selected = now + more.count; expanded = open }
        isEmptyResult = rows.isEmpty
        back = (query, (back?.query == query ? back!.words : []) + more.map { $0.word.lowercased() })
    }

    // MARK: AI 추천

    /// 한 글자이거나 아직 조합 중인 말, 여러 단어를 비교하는 입력은 묻지 않는다.
    static func canAsk(_ query: String) -> Bool {
        (2...40).contains(query.count) && isHangul(query) && query.range(of: "[ㄱ-ㅎㅏ-ㅣ]", options: .regularExpression) == nil && wordsToCompare(query).count == 1
    }
    var canSuggest: Bool { canUseAI && asking == .no && Self.canAsk(query) && !rows.contains { $0.kind == .ai } }

    /// 한영사전에 없는 말. AI를 쓸 수 없거나 답이 없으면 어미를 뗀 말로 찾는다.
    private func fill(_ query: String) async {
        if canUseAI {
            asking = .soon
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            let found = await ask(query)
            guard !Task.isCancelled else { return }
            if !found.isEmpty { show(found, first: false); return }
        }
        let selection = app.selection
        let more = await app.lookup.run { d in Search(dicts: d, sources: selection.usable(in: d)).related(query) { loc("‘%@’의 관련 단어", $0) } } ?? []
        if !Task.isCancelled, !more.isEmpty { insert(more, at: rows.prefix { $0.kind == .sense }.count) }
    }

    /// 사용자가 AI 추천을 골랐을 때. 바로 보이게 맨 위에 둔다.
    func suggest() {
        guard canSuggest else { return }
        let query = query
        action = nil
        work?.cancel()
        work = Task {
            let found = await ask(query)
            guard !Task.isCancelled else { return }
            if found.isEmpty { tell(loc("AI가 알맞은 표현을 찾지 못했습니다")) } else { show(found, first: true) }
        }
    }

    private func ask(_ query: String) async -> [Row] {
        asking = .now
        let selection = app.selection
        let context = await app.lookup.run { d in Search(dicts: d, sources: selection.usable(in: d)).context(of: query) } ?? (meaning: "", example: "")
        let words = Task.isCancelled ? [] : await answer(query, context.meaning, context.example)
        guard !Task.isCancelled else { return [] }
        let note = context.example.isEmpty ? loc("사전에 없는 표현") : loc("‘%@’에 맞춘 표현", context.example.trimmingCharacters(in: .punctuationCharacters))
        let found = await app.lookup.run { d in Search(dicts: d, sources: selection.usable(in: d)).suggestions(words, for: query, phrase: note) } ?? []
        guard !Task.isCancelled else { return [] }
        asking = .no
        if !found.isEmpty { suggested[query] = found }
        return found
    }

    var patience = Duration.seconds(8)
    /// AI의 답. 거부하거나 너무 오래 걸리면 빈 목록
    private func answer(_ query: String, _ meaning: String, _ example: String) async -> [String] {
        let suggest = app.suggestAI, patience = patience
        return await withTaskGroup(of: [String].self) { group in
            group.addTask { (try? await suggest(query, meaning, example)) ?? [] }
            group.addTask { try? await Task.sleep(for: patience); return [] }
            defer { group.cancelAll() }
            return await group.next() ?? []
        }
    }

    private func show(_ found: [Row], first: Bool) {
        insert(found, at: first ? 0 : rows.prefix { $0.kind == .sense }.count)
        if first { (selected, expanded) = (0, false) }
    }

    func move(_ by: Int) { if !rows.isEmpty { selected = min(max(selected + by, 0), rows.count - 1) } }
    /// 고른 줄의 단어로 채운다. 달라지는 것이 없으면 false.
    func complete() -> Bool { guard let r = current, r.word != text else { return false }; look(up: r); return true }
    private func look(up r: Row) {
        picked = r.language.map { (r.word, $0) }
        if text == r.word { search() } else { text = r.word }
    }

    struct Action { let title: String, key: String, run: @MainActor () -> Void }
    var actions: [Action] {
        let r = current
        return (r?.saving == nil ? [] : [Action(title: loc("저장"), key: "⌘↩", run: save)])
            + (r == nil ? [] : [Action(title: loc("비교·AI 설명"), key: "⌥↩", run: compare)])
            + (canSuggest ? [Action(title: loc("AI 추천"), key: "⌘I", run: suggest)] : [])
            + (toSay == nil ? [] : [Action(title: loc("듣기"), key: "⌘L", run: speak)])
            + (r?.copy.isEmpty == false ? [Action(title: loc("복사"), key: "⌘C", run: copy)] : [])
            + [Action(title: loc("단어장"), key: "", run: { [weak self] in self?.onOpen(.notebook) }), Action(title: loc("설정"), key: "", run: { [weak self] in self?.onOpen(.settings) })]
    }

    /// 키보드 단추는 아래쪽 단추 다음 자리에 있다. 입력칸에서 ⇧Tab을 누르면 바로 간다.
    var isOnKeyboard: Bool { action == actions.count }

    /// 단추 사이를 옮긴다. 양 끝을 지나면 입력칸으로 돌아온다.
    func step(_ by: Int) {
        let n = actions.count + (app.keyboard.canSwitch ? 1 : 0), i = (action ?? (by > 0 ? -1 : n)) + by
        action = (0..<n).contains(i) ? i : nil
    }
    func leaveActions() { action = nil }
    func press() { if isOnKeyboard { app.keyboard.next() } else if let i = action, actions.indices.contains(i) { actions[i].run() } else { choose(selected) } }

    /// Enter, 클릭, ⌘숫자: 뜻이면 그 자리에서 펼치거나 접고, 후보나 추천 단어이면 그 단어로 다시 찾는다.
    func choose(_ i: Int) {
        guard rows.indices.contains(i) else { return }
        guard rows[i].kind == .sense else { look(up: rows[i]); return }
        let open = selected != i || !expanded
        selected = i
        expanded = open
    }

    func save() {
        guard let r = current, let s = r.saving else { return }
        if app.notebook.add(words: [r.word], meaning: s.meaning, example: s.example, origins: origins(of: r)) != nil { app.onSaved() }
        tell(app.notebook.problem ?? loc("‘%@’ 단어장에 저장했습니다", r.word))
    }

    private func tell(_ text: String) {
        notice = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in if self?.notice == text { self?.notice = "" } }
    }

    private func origins(of r: Row) -> [String: Foreign] {
        guard let l = r.language, l.isLatin else { return [:] }
        return Dictionary((r.compare + [r.word]).map { ($0.lowercased(), l) }) { a, _ in a }
    }

    func compare() {
        let typed = wordsToCompare(text)
        // 우리말을 찾고 바로 누르면 우리말을 그대로 넘겨, 비교 창에서 영어 후보를 고를 수 있게 한다.
        let asIs = typed.count > 1 || (selected == 0 && current?.kind == .korean)
        // 한영사전에 없는 말의 국어 뜻을 고른 채 누르면 AI가 찾은 영어 표현을 비교한다.
        let fromAI = current?.kind == .sense && isHangul(current?.word ?? "") ? rows.first { $0.kind == .ai || $0.kind == .related }?.compare : nil
        guard let words = asIs ? typed : fromAI ?? current?.compare, !words.isEmpty else { return }
        app.compare(words, adding: true, origins: asIs ? [:] : current.map(origins) ?? [:])
        app.keyboard.isHandedOver = true
        onOpen(.compare)
    }

    /// 고른 줄에서 읽어 줄 말. 없으면 nil
    private var toSay: String? { current?.toSay(text.trimmingCharacters(in: .whitespacesAndNewlines), in: app.speaker.language) }

    func speak() {
        guard let r = current, let word = toSay else { return }
        Task { if let s = await app.lookup.run({ $0.spoken(word, r.source, sound: word == r.word ? r.sound : "", pos: r.pos) }) { app.speaker.say([s]) } }
    }

    func copy() {
        guard let r = current, !r.copy.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(r.copy, forType: .string)
        close()
    }
}

/// 쓰던 앱을 그대로 둔 채 위에 뜨는 검색창. 다른 곳을 누르면 사라진다.
final class QuickPanel: NSPanel {
    private let model: QuickModel
    private var monitor: Any?, moved: Any?
    var onDismiss: () -> Void = {}   // 사용자가 검색창을 닫았을 때. 다른 곳을 눌러 사라질 때는 부르지 않는다.
    static let width: CGFloat = 760   // 둘레의 투명한 그림자 자리를 포함한다.

    init(model: QuickModel, notebook: Notebook) {
        self.model = model
        super.init(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 104), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        (level, isOpaque, backgroundColor, hasShadow, isReleasedWhenClosed, hidesOnDeactivate) = (.floating, false, .clear, false, false, false)
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        animationBehavior = .utilityWindow
        let host = NSHostingView(rootView: QuickView(model: model, app: model.app, notebook: notebook, keyboard: model.app.keyboard))
        host.sizingOptions = []   // 높이는 아래 onResize에서 맞춘다.
        contentView = host
        // 위쪽은 그대로 두고 항목 수에 맞춰 아래로 늘이고 줄인다.
        model.onResize = { [weak self] height in
            guard let self, abs(frame.height - height) > 0.5 else { return }
            setFrame(NSRect(x: frame.minX, y: frame.maxY - height, width: frame.width, height: height), display: true)
        }
        model.close = { [weak self] in self?.dismiss() }
        moved = NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: self, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, NSEvent.pressedMouseButtons & 1 != 0, let screen = self.screen else { return }   // 끌어서 옮긴 경우만
                self.rememberPlace(in: screen.visibleFrame, on: screen)
            }
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, NSApp.keyWindow === self else { return event }
            return handle(event) ? nil : event
        }
    }

    override var canBecomeKey: Bool { true }
    private var leftAt = -Double.infinity
    /// 다른 곳을 눌러 방금 사라졌는지
    var wasJustLeft: Bool { ProcessInfo.processInfo.systemUptime - leftAt < 0.5 }
    override func resignKey() {
        super.resignKey()
        if isVisible { leftAt = ProcessInfo.processInfo.systemUptime }
        orderOut(nil)
    }
    override func cancelOperation(_ sender: Any?) { dismiss() }
    private func dismiss() { orderOut(nil); onDismiss() }
    override func orderOut(_ sender: Any?) {
        if !model.app.keyboard.isHandedOver { model.app.keyboard.end() }   // 쓰던 앱으로 돌아가기 전에 키보드부터 되돌린다.
        super.orderOut(sender)
    }

    func toggle() {
        if isVisible { dismiss(); return }
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        goHome()
        model.leaveActions()
        makeKeyAndOrderFront(nil)
        model.search()   // 사전 선택이 바뀌었을 수 있으므로 다시 찾는다.
        focusField()
        model.app.keyboard.begin()   // 입력칸에 커서가 놓인 뒤에 바꿔야 이 창에 적용된다.
    }

    /// 큰 창에서 Esc로 돌아왔을 때. 자리, 단어, 고른 줄을 떠날 때 그대로 보여 준다.
    func resume() {
        model.leaveActions()
        makeKeyAndOrderFront(nil)
        model.refresh()
        focusField()
        model.app.keyboard.resume()
    }

    /// 입력칸에 커서를 둔다. 적어 둔 단어가 선택되어 바로 새로 입력할 수 있다.
    func focusField() {
        contentView?.layoutSubtreeIfNeeded()   // 처음 열 때는 화면을 한 번 배치해야 입력칸이 만들어진다.
        if let field = contentView?.firstField { makeFirstResponder(field) }
    }

    /// 기억한 모니터의 기억한 자리로 간다. 옮긴 적이 없거나 그 모니터가 연결되어 있지 않으면 주 모니터에 연다.
    func goHome() {
        let id = UserDefaults.standard.string(forKey: Self.screenKey)
        if let screen = NSScreen.screens.first(where: { Self.id(of: $0) == id }) ?? NSScreen.screens.first { place(in: screen.visibleFrame) }   // 첫 번째가 주 모니터
    }

    /// 모니터를 다시 연결해도 바뀌지 않는 이름
    static func id(of screen: NSScreen) -> String? {
        guard let n = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32, let uuid = CGDisplayCreateUUIDFromDisplayID(n)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String?
    }

    /// 화면 위쪽에 두고, 화면 아래까지 들어가는 만큼만 목록을 늘린다. 입력칸, 안내 줄, 그림자 자리는 뺀다.
    func place(in area: NSRect) {
        let spot = UserDefaults.standard.array(forKey: Self.placeKey) as? [Double] ?? [0.5, 0.08]
        // 옮겨 둔 자리가 이 화면에서 벗어나지 않게 한다.
        let x = min(max(area.minX + area.width * spot[0], area.minX + frame.width / 2), max(area.maxX - frame.width / 2, area.minX + frame.width / 2))
        let top = area.maxY - area.height * min(max(spot[1], 0), 0.6)
        setFrameOrigin(NSPoint(x: x - frame.width / 2, y: top - frame.height))
        fitList(in: area)
    }

    private static let shadow: CGFloat = 16   // 검색창 위쪽의 투명한 그림자 자리

    /// 큰 창이 이 검색창 자리에 열릴 위치. 가운데와 위쪽을 맞추고, 화면을 벗어나면 안으로 들인다.
    static func windowFrame(size: NSSize, for quick: NSRect, in area: NSRect) -> NSRect {
        let (w, h) = (min(size.width, area.width), min(size.height, area.height))
        return NSRect(x: min(max(quick.midX - w / 2, area.minX), area.maxX - w).rounded(), y: min(max(quick.maxY - shadow - h, area.minY), area.maxY - h).rounded(), width: w, height: h)
    }

    /// 창을 옮겼는지. 크기만 바꾸면 맞은편 변은 제자리에 남는다.
    static func isMoved(_ a: NSRect, _ b: NSRect) -> Bool {
        (a.minX != b.minX && a.maxX != b.maxX) || (a.minY != b.minY && a.maxY != b.maxY)
    }

    /// 큰 창을 옮기면 검색창도 그 자리로 옮기고 기억한다.
    func follow(_ window: NSRect, on screen: NSScreen) {
        let area = screen.visibleFrame
        let x = min(max(window.midX, area.minX + frame.width / 2), max(area.maxX - frame.width / 2, area.minX + frame.width / 2))
        let top = min(max(window.maxY + Self.shadow, area.maxY - area.height * 0.6), area.maxY)
        setFrameOrigin(NSPoint(x: x - frame.width / 2, y: top - frame.height))
        rememberPlace(in: area, on: screen)
    }

    /// ⌘ 단축키. 앱이 앞에 있지 않으면 performKeyEquivalent까지 오지 않으므로, 앱에 들어온 키를 먼저 살펴 직접 처리한다.
    private func handle(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if flags.isEmpty, event.keyCode == 49, model.action != nil { model.press(); return true }   // 단추를 고른 상태에서는 Space도 누르기
        if flags == .option, event.keyCode == 36 || event.keyCode == 76 {   // 한글 입력기가 ⌥Enter를 한자 변환에 쓰므로 먼저 받는다.
            commit(); model.compare(); return true
        }
        if flags == .command {
            if event.keyCode == 36 || event.keyCode == 76 { commit(); model.save(); return true }
            if let n = Self.digits.firstIndex(of: event.keyCode) { model.choose(n); return true }
            if event.keyCode == 40 { commit(); model.app.keyboard.next(); return true }   // ⌘K
            if event.keyCode == 34 { commit(); model.suggest(); return true }   // ⌘I
            if event.keyCode == 37 { commit(); model.speak(); return true }   // ⌘L
            if event.keyCode == 8, (firstResponder as? NSTextView)?.selectedRange().length ?? 0 == 0 { model.copy(); return true }
        }
        let edit: [UInt16: Selector] = [0: #selector(NSText.selectAll), 7: #selector(NSText.cut), 8: #selector(NSText.copy(_:)), 9: #selector(NSText.paste), 6: Selector(("undo:"))]
        guard let action = flags == .command ? edit[event.keyCode] : flags == [.command, .shift] && event.keyCode == 6 ? Selector(("redo:")) : nil else { return false }
        return firstResponder?.tryToPerform(action, with: self) ?? false
    }
    private func commit() { if let s = finishComposing() { model.text = s } }

    // MARK: 창 옮기기

    /// 입력한 글자를 뺀 위쪽 줄과 맨 아래 안내 글을 끌면 창이 움직인다.
    func isHandle(_ p: NSPoint) -> Bool {
        let y = frame.height - p.y
        if (16...74).contains(y), p.x >= model.keyboardLeft { return false }
        if (16...74).contains(y), let field = contentView?.firstField {
            let left = field.convert(NSPoint.zero, to: nil).x, width = (field.stringValue as NSString).size(withAttributes: [.font: field.font!]).width
            return !(left - 4...left + max(width, 40) + 12).contains(p.x)
        }
        return !model.rows.isEmpty && (28...62).contains(p.y) && p.x < model.barLeft
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, isHandle(event.locationInWindow) { performDrag(with: event) } else { super.sendEvent(event) }
    }

    /// 옮긴 모니터와 자리를 기억한다. 자리는 화면 크기에 대한 비율이라 다른 모니터에서도 비슷한 곳에 열린다.
    func rememberPlace(in area: NSRect, on screen: NSScreen? = nil) {
        UserDefaults.standard.set(screen.flatMap(Self.id), forKey: Self.screenKey)
        let spot = [(frame.midX - area.minX) / area.width, (area.maxY - frame.maxY) / area.height]
        UserDefaults.standard.set(spot.map(Double.init), forKey: Self.placeKey)
        fitList(in: area)
    }
    private func fitList(in area: NSRect) { model.maxList = max(frame.maxY - area.minY - 146, 200) }
    private static let placeKey = "quickPlace", screenKey = "quickScreen"
    private static let digits: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25]   // 자판의 1~9 자리
}

private extension NSView {
    var firstField: NSTextField? { (self as? NSTextField).flatMap { $0.isEditable ? $0 : nil } ?? subviews.lazy.compactMap(\.firstField).first }
}

/// 화살표, Enter, Tab을 목록 이동에 쓰는 입력칸. 한글을 조합하는 동안에는 입력기가 키를 먼저 쓴다.
struct QuickField: NSViewRepresentable {
    @ObservedObject var model: QuickModel
    let placeholder: String

    func makeNSView(context: Context) -> NSTextField {
        let f = NSTextField()
        (f.isBordered, f.drawsBackground, f.focusRingType, f.font) = (false, false, .none, .systemFont(ofSize: 26))
        f.cell?.isScrollable = true
        f.cell?.wraps = false
        f.delegate = context.coordinator
        f.setAccessibilityLabel(placeholder)
        return f
    }
    func updateNSView(_ f: NSTextField, context: Context) {
        f.placeholderString = placeholder
        // 조합 중인 한글을 끊지 않도록 글이 실제로 다를 때만 바꾼다.
        if f.stringValue != model.text { f.stringValue = model.text; f.currentEditor()?.selectedRange = NSRange(location: model.text.utf16.count, length: 0) }
    }
    func makeCoordinator() -> Keys { Keys(model) }

    @MainActor final class Keys: NSObject, NSTextFieldDelegate {
        let model: QuickModel
        init(_ model: QuickModel) { self.model = model }
        func controlTextDidChange(_ note: Notification) { if let f = note.object as? NSTextField { model.text = f.stringValue } }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            switch command {
            case #selector(NSResponder.moveDown): model.move(1)
            case #selector(NSResponder.moveUp): model.move(-1)
            case #selector(NSResponder.scrollPageDown), #selector(NSResponder.pageDown): model.move(8)
            case #selector(NSResponder.scrollPageUp), #selector(NSResponder.pageUp): model.move(-8)
            case #selector(NSResponder.insertNewline): model.press()
            case #selector(NSResponder.insertTab): model.step(1)
            case #selector(NSResponder.insertBacktab): model.step(-1)
            case #selector(NSResponder.moveLeft) where model.action != nil: model.step(-1)
            case #selector(NSResponder.moveRight) where model.action != nil: model.step(1)
            // 글 끝에서 →를 누르면 고른 줄의 단어로 채운다.
            case #selector(NSResponder.moveRight): return textView.selectedRange() == NSRange(location: textView.string.utf16.count, length: 0) && model.complete()
            case #selector(NSResponder.cancelOperation): if model.action != nil { model.leaveActions() } else { model.close() }
            default: return false
            }
            return true
        }
    }
}

struct QuickView: View {
    @ObservedObject var model: QuickModel
    @ObservedObject var app: AppModel
    @ObservedObject var notebook: Notebook
    @ObservedObject var keyboard: ForcedKeyboard
    @State private var height: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: Icon.search)
                QuickField(model: model, placeholder: loc("영어나 한국어 단어")).frame(height: 34)
                if keyboard.canSwitch, let id = keyboard.active { switcher(id) }
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            if !model.rows.isEmpty {
                Divider()
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(Array(model.rows.enumerated()), id: \.element.id) { i, row in
                                QuickRow(row: row, number: i, on: i == model.selected, expanded: i == model.selected && model.expanded, saved: isFirst(i) && row.saving != nil && notebook.contains([row.word]))
                                    .id(i).contentShape(Rectangle()).onTapGesture { model.choose(i) }
                            }
                        }
                        .padding(8)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                    }
                    .frame(height: min(height, model.maxList))
                    .onChange(of: model.selected) { scroll.scrollTo(model.selected) }
                    .onChange(of: model.expanded) { scroll.scrollTo(model.selected) }
                }
            } else if model.isEmptyResult, model.asking == .no {
                Divider()
                Text(app.lookup.isAvailable ? loc("찾는 단어가 없습니다. 철자를 확인하세요.") : loc("이 macOS 버전에서는 기본 사전을 조회할 수 없습니다.")).foregroundStyle(.secondary).padding(14)
            }
            if model.asking == .now || model.asking == .soon && model.isEmptyResult { Divider(); waiting }
            if !model.rows.isEmpty || model.action != nil { Divider(); bar }
        }
        .background { RoundedRectangle(cornerRadius: 16).fill(Color(nsColor: .windowBackgroundColor)).shadow(color: .black.opacity(0.3), radius: 14, y: 6) }
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.12)) }
        .padding(.horizontal, 25).padding(.top, 16).padding(.bottom, 28)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.onResize($0) }
        .frame(width: QuickPanel.width).frame(maxHeight: .infinity, alignment: .top)
    }

    private var waiting: some View {
        HStack(spacing: 8) { ProgressView().controlSize(.small); Text(loc("AI가 영어 표현을 찾는 중…")).foregroundStyle(.secondary) }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.vertical, 10)
    }

    /// 지금 키보드를 보여 주고, 누르면 다음 키보드로 바꾼다.
    private func switcher(_ id: String) -> some View {
        let on = model.isOnKeyboard, help = loc("키보드 바꾸기 (지금: %@)", keyboard.activeName)
        return Button(action: keyboard.next) {
            HStack(spacing: 4) { Text(Keyboard.label(id)).fontWeight(.semibold).frame(minWidth: 18); Text("⌘K").opacity(0.65) }.font(.caption).padding(.horizontal, 8).padding(.vertical, 5)
                .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .background(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary), in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain).fixedSize().help(help).accessibilityLabel(help).accessibilityAddTraits(on ? .isSelected : [])
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: { model.keyboardLeft = $0 }
    }

    /// 저장 표시는 같은 단어의 첫 줄에만 붙인다.
    private func isFirst(_ i: Int) -> Bool { i == 0 || model.rows[i - 1].word != model.rows[i].word }

    private var bar: some View {
        HStack(spacing: 6) {
            Text(model.notice.isEmpty ? hint : model.notice).font(model.notice.isEmpty ? .caption : .caption.bold()).foregroundStyle(model.notice.isEmpty ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.accentColor)).lineLimit(1)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                ForEach(Array(model.actions.enumerated()), id: \.offset) { i, a in
                    let on = model.action == i
                    Button(action: a.run) {
                        HStack(spacing: 4) { Text(a.title); if !a.key.isEmpty { Text(a.key).opacity(0.65) } }.font(.caption).padding(.horizontal, 8).padding(.vertical, 4)
                            .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                            .background(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary), in: RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .fixedSize().onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: { model.barLeft = $0 }
        }
        .padding(.vertical, 5).padding(.leading, 18).padding(.trailing, 10)
    }

    private var hint: String {
        if model.action != nil { return loc("⇥ 다음     ↩ 누르기     esc 돌아가기") }
        let enter = model.current?.kind != .sense ? loc("↩ 이 단어 찾기") : model.expanded ? loc("↩ 접기") : loc("↩ 펼쳐 보기")
        return [enter, loc("⇥ 기능 고르기"), model.current?.word == model.text ? nil : loc("→ 자동완성")].compactMap { $0 }.joined(separator: "     ")
    }
}

struct QuickRow: View {
    let row: Row, number: Int, on: Bool, expanded: Bool, saved: Bool

    private var label: String {
        switch row.kind { case .suggested: loc("추천 단어"); case .single: loc("낱말로 찾기"); case .guess: loc("혹시 이 단어인가요?"); case .ai: loc("AI 추천"); default: "" }
    }
    private var badge: (text: String, color: Color) {
        if row.kind == .ai { return ("AI", .pink) }
        return switch row.source.map({ Style.of($0).badge }) {
        case .koreanEnglish: ("한", .blue)
        case .american: ("EN", .red)
        case .british: ("UK", .indigo)
        case .synonyms: (loc("유"), .green)
        case .korean: (loc("국"), .orange)
        case .japanese: ("日", .purple)
        case .french: ("FR", .teal)
        case nil: (row.kind == .back ? "↩︎" : "→", .gray)
        case .other: (loc("사전"), .gray)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(badge.text).font(.system(size: 13, weight: .bold)).foregroundStyle(.white).frame(width: 34, height: 34).background(badge.color.gradient, in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(row.kind == .back ? loc("‘%@’ 단어 목록으로 돌아가기", row.word) : row.title).font(.system(size: 16)).lineLimit(expanded ? nil : 2).fixedSize(horizontal: false, vertical: expanded)
                let detail = [label, row.detail].filter { !$0.isEmpty }.joined(separator: "   ")
                if !detail.isEmpty { Text(detail).font(.system(size: 12)).foregroundStyle(on ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary)).lineLimit(expanded ? nil : 1).fixedSize(horizontal: false, vertical: expanded) }
                if expanded {
                    ForEach(Array(row.more.filter { !$0.isEmpty && !row.detail.hasSuffix($0) }.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.system(size: 13)).foregroundStyle(.white.opacity(0.92)).fixedSize(horizontal: false, vertical: true).padding(.top, 3)
                    }
                }
            }
            .frame(minHeight: 34)
            Spacer(minLength: 0)
            if saved { Image(systemName: "bookmark.fill").help(loc("단어장에 있음")).accessibilityLabel(loc("단어장에 있음")) }
            if number < 9 { Text(on ? "↩" : "⌘\(number + 1)").font(.system(size: 13)).foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.tertiary)).frame(width: 28, alignment: .trailing) }
        }
        .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 9))
        .accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

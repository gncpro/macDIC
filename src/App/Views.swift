import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var notebook: Notebook
    @FocusState private var stop: String?

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $model.tab) { ForEach(AppModel.Tab.allCases, id: \.self) { Text($0.title) } }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                .id(model.language)   // 탭 이름은 새로 만들어야 바뀐다.
                .stop("tabs", $stop, move: moveTab) { focusFirst() }.padding(10)
            Divider()
            if let problem = notebook.problem { Text(problem).font(.callout).foregroundStyle(.red).textSelection(.enabled).padding(8) }
            switch model.tab {
            case .compare: CompareView(model: model, notebook: notebook, stop: $stop)
            case .notebook: NotebookView(model: model, notebook: notebook, stop: $stop)
            case .settings: SettingsView(model: model, hotKeys: model.hotKeys, updates: model.updates, keyboard: model.keyboard, share: model.share, speaker: model.speaker, stop: $stop)
            }
            Divider()
            Text(loc("⇥ ⇧⇥ 옮기기     ←→ 고르기     ↩ 누르기     ⌘1–3 화면 바꾸기     ⌘F 찾기") + "     " + (model.isFromQuick ? loc("esc 검색창으로") : loc("esc 닫기"))).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                .padding(.vertical, 5).frame(maxWidth: .infinity)
        }
        .frame(minWidth: 560, minHeight: 420)
        .onAppear(perform: focusFirst)
        .task {
            // Apple AI가 막혀 있으면 창이 보이는 동안 계속 확인해, 켜거나 준비되는 대로 알린다.
            model.refreshAI()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                if model.blocked != nil, NSApp.windows.contains(where: { $0 is PanelWindow && $0.occlusionState.contains(.visible) }) { model.refreshAI() }
            }
        }
        .onChange(of: model.focusRequest) { focusFirst() }
        .onChange(of: model.tab) { if stop != "tabs" { focusFirst() } }   // 화살표로 화면을 고르는 중이면 그 자리에 둔다.
        .onReceive(model.findKey) { if model.tab == .settings { model.tab = .compare } else { stop = model.tab == .compare ? "input" : "search" } }
    }

    /// 화면마다 처음 놓이는 자리. 새 화면이 만들어진 다음에 옮긴다.
    private func focusFirst() {
        DispatchQueue.main.async {
            switch model.tab {
            case .compare: stop = "input"
            case .notebook: stop = notebook.active.isEmpty ? "search" : "list"
            case .settings: stop = model.settingsStart
            }
        }
    }

    private func moveTab(_ by: Int) {
        let all = AppModel.Tab.allCases, i = all.firstIndex(of: model.tab)! + by
        if all.indices.contains(i) { model.tab = all[i] }
    }
}

/// 시스템 설정의 「Siri」(macOS 26에서는 「Apple Intelligence 및 Siri」)를 연다. 그 화면이 없으면 시스템 설정만 연다.
@MainActor func openAISettings() {
    if NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Siri-Settings.extension")!) { return }
    if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") { NSWorkspace.shared.openApplication(at: app, configuration: .init()) }
}

/// 음성을 내려받는 시스템 설정의 「읽기 및 말하기」를 연다.
@MainActor func openVoiceSettings() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?AX_FEATURE_SPOKENCONTENT")!) }

// MARK: - 찾기·비교

struct CompareView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var notebook: Notebook
    let stop: StopFocus

    /// Tab 순서: 입력, 문장, 후보, 저장, 단어마다 저장과 유의어. 찾기 단추는 입력칸의 ↩와 같으므로 넣지 않는다.
    private var order: [String] {
        let cards = model.result.cards
        var ids = ["input"]
        if cards.count > 1 { ids += model.sentence.isEmpty ? ["sentence"] : ["sentence", "ask"] }
        if !model.result.candidates.isEmpty { ids.append("candidates") }
        if cards.count > 1 { ids += canTurnOnAI ? ["saveAll", "aiSettings"] : ["saveAll"] }
        for c in cards { ids += model.canSay(c) ? ["say-" + c.word, "save-" + c.word] : ["save-" + c.word]; ids += c.sections.filter(\.isThesaurus).map { "syn-\(c.word)-\($0.id)" } }
        return ids + ["tabs"]
    }
    private var canTurnOnAI: Bool { model.blocked == .off && model.ai == .message(Explainer.Blocked.off.text) }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                TextField(loc("단어를 쉼표로 나눠 입력 (예: humble, modest)"), text: $model.input).textFieldStyle(.roundedBorder).font(.title3)
                    .textStop("input", stop).onSubmit(model.search)
                Button(loc("찾기"), action: model.search).buttonStyle(.borderedProminent)
            }
            // 고를 단어가 둘은 있어야 쓸 수 있다. 칸은 늘 두어 화면이 밀리지 않게 하고, 쓸 수 없을 때는 까닭을 보여 준다.
            let ready = model.result.cards.count > 1
            HStack {
                TextField(ready ? loc("쓰려는 문장이나 상황 (선택)") : loc("쓰려는 문장이나 상황: 단어를 두 개 이상 넣으면 쓸 수 있습니다"), text: ready ? $model.sentence : .constant(""))
                    .textFieldStyle(.roundedBorder).textStop("sentence", stop).onSubmit(model.explain).opacity(ready ? 1 : 0.55)
                Button(loc("이 문장에 맞는 단어는?"), action: model.explain).disabled(model.sentence.isEmpty).stop("ask", stop, action: model.explain)
            }
            .disabled(!ready)
        }
        .padding(12)
        .onReceive(model.tabKey) { stop.wrappedValue = KeyStops.next(order, from: stop.wrappedValue, by: $0) }
        ScrollViewReader { scroll in ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !model.result.candidates.isEmpty { candidates }
                if !model.result.missing.isEmpty { Text(loc("사전에 없는 단어: %@", model.result.missing.joined(separator: ", "))).foregroundStyle(.secondary) }
                if model.result.cards.count > 1 { difference }
                HStack(alignment: .top, spacing: 12) {
                    ForEach(model.result.cards) { CardView(card: $0, model: model, notebook: notebook, stop: stop) }
                }
                if !model.lookup.isAvailable { Text(loc("이 macOS 버전에서는 기본 사전을 조회할 수 없습니다.")).foregroundStyle(.secondary) }
            }
            .padding([.horizontal, .bottom], 12).padding(.top, 5).frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: stop.wrappedValue) { _, id in if let id { withAnimation { scroll.scrollTo(id, anchor: .center) } } } }
        .overlay { if model.isSearching, model.result.cards.isEmpty { ProgressView() } }
        Divider()
        Text(loc("어떤 단어든 쉼표(,)로 나눠 입력하면 비교합니다 (4개까지). 예: humble, modest     유의어는 눌러서 바로 더할 수도 있습니다.")).font(.callout).foregroundStyle(.secondary)
            .padding(.horizontal, 12).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading)
    }

    private var candidates: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(!model.languages.isEmpty ? loc("비교할 단어를 고르세요 (4개까지)") : loc("비교할 영어 단어를 고르세요 (4개까지)")).font(.caption).foregroundStyle(.secondary)
            let shown = Array(model.result.candidates.prefix(20))
            ChipGroup(id: "candidates", focus: stop, words: shown.map(\.candidate.word), chosen: model.compared, help: { w in shown.first { $0.candidate.word == w }?.korean ?? "" }, toggle: model.toggle)
        }
    }

    private var difference: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(loc("차이")).font(.headline)
                if case .writing = model.ai { ProgressView().controlSize(.small) }
                Spacer()
                let words = model.result.cards.map(\.title)
                let saved = notebook.contains(words)
                Button(action: model.toggleSavedComparison) { Label(saved ? loc("비교 저장됨") : loc("비교를 단어장에 저장"), systemImage: saved ? "bookmark.fill" : "bookmark") }
                    .help(saved ? loc("단어장에서 빼기 (휴지통에 보관)") : "")
                    .stop("saveAll", stop, action: model.toggleSavedComparison)
            }
            switch model.ai {
            case .writing(let t), .done(let t):
                Text(t.isEmpty ? loc("설명을 쓰는 중…") : t).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                Text(loc("Apple AI가 사전 뜻을 바탕으로 쓴 설명입니다. 틀릴 수 있으니 아래 사전 뜻과 함께 보세요.")).font(.caption).foregroundStyle(.secondary)
            case .message(let t):
                Text(t).foregroundStyle(.secondary)
                if canTurnOnAI { Button(loc("시스템 설정 열기"), action: openAISettings).stop("aiSettings", stop, action: openAISettings) }
            case .none: EmptyView()
            }
            if !model.result.toolkit.isEmpty {
                Divider()
                Text(loc("함께 자주 쓰는 말")).font(.subheadline.bold())
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 3) {
                    ForEach(Array(model.result.toolkit.enumerated()), id: \.offset) { i, row in
                        GridRow { ForEach(Array(row.enumerated()), id: \.offset) { Text($1).fontWeight(i == 0 ? .semibold : .regular) } }
                    }
                }
            }
            if let r = model.result.rightWord {
                Divider()
                Text(loc("알맞은 단어 고르기: %@", r.heading)).font(.subheadline.bold())
                Text(r.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct CardView: View {
    let card: Card
    @ObservedObject var model: AppModel
    @ObservedObject var notebook: Notebook
    let stop: StopFocus

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(card.title).font(.title2.bold()).textSelection(.enabled)
                if !card.pron.isEmpty { Text("|\(card.pron)|").foregroundStyle(.secondary) }
                if model.canSay(card) {
                    Button { model.speaker.say(card.spoken) } label: { Image(systemName: "speaker.wave.2") }
                        .buttonStyle(.borderless).help(loc("발음 듣기 (⌘L: 모든 단어)")).accessibilityLabel(loc("발음 듣기"))
                        .stop("say-" + card.word, stop) { model.speaker.say(card.spoken) }
                }
                Spacer(minLength: 0)
                let saved = notebook.contains([card.title])
                Button { model.toggleSaved(card) } label: { Image(systemName: saved ? "bookmark.fill" : "bookmark") }
                    .buttonStyle(.borderless).help(saved ? loc("단어장에서 빼기 (휴지통에 보관)") : loc("단어장에 저장")).accessibilityLabel(saved ? loc("단어장에서 빼기 (휴지통에 보관)") : loc("단어장에 저장"))
                    .stop("save-" + card.word, stop) { model.toggleSaved(card) }
            }
            ForEach(card.sections) { s in
                VStack(alignment: .leading, spacing: 6) {
                    Text(s.name).font(.caption).foregroundStyle(.secondary)
                    if s.isThesaurus {
                        ChipGroup(id: "syn-\(card.word)-\(s.id)", focus: stop, words: synonyms(s), chosen: model.compared, help: { _ in loc("비교에 더하기") }, toggle: model.toggle)
                    } else {
                        ForEach(Array(s.senses.prefix(5).enumerated()), id: \.offset) { _, sense in
                            VStack(alignment: .leading, spacing: 1) {
                                Text((sense.pos.isEmpty ? "" : "[\(sense.pos)] ") + sense.meaning).fixedSize(horizontal: false, vertical: true)
                                if !sense.example.isEmpty { Text(sense.example).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                            }
                            .textSelection(.enabled)
                        }
                    }
                }
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .topLeading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }

    private func synonyms(_ s: Card.Section) -> [String] {
        var seen = Set<String>()
        return Array(s.senses.flatMap { $0.meaning.components(separatedBy: ", ").prefix(8).flatMap(alternatives) }.filter { seen.insert($0).inserted }.prefix(14))
    }
}

// MARK: - 단어장

struct NotebookView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var notebook: Notebook
    @State private var search = ""
    @State private var showTrash = false
    @AppStorage("splitLanguages") private var splitLanguages = false
    @State private var asking = false
    let stop: StopFocus

    /// Tab 순서: 찾기, 목록, 고른 단어의 뜻·예문·메모와 단추, 그다음 목록 전체를 다루는 단추
    private var order: [String] {
        var ids = ["search"]
        if !shown.isEmpty { ids.append("list") }
        if shown.contains(where: { $0.id == model.selectedNote }) { ids += ["meaning", "example", "memo", "again", "trash"] }
        ids.append("showTrash")
        if !shown.isEmpty { ids.append("all") }
        if !notebook.active.isEmpty { ids.append("csv") }
        return ids + ["tabs"]
    }

    private var shown: [Note] {
        (showTrash ? notebook.trashed : notebook.active).filter { n in
            search.isEmpty || [n.title, n.meaning, n.memo, n.example].contains { $0.localizedCaseInsensitiveContains(search) }
        }
    }

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                TextField(loc("단어, 뜻, 메모에서 찾기"), text: $search).textFieldStyle(.roundedBorder).textStop("search", stop).padding(8)
                List(selection: $model.selectedNote) {
                    if splitLanguages {
                        ForEach(WordLanguage.groups(shown), id: \.language) { g in
                            Section("\(g.language.name) \(g.notes.count)") { ForEach(g.notes, content: row) }
                        }
                    } else { ForEach(shown, content: row) }
                }
                .focused(stop, equals: "list")
                .onKeyPress(.return) { stop.wrappedValue = "meaning"; return .handled }
                .overlay { if shown.isEmpty { Text(showTrash ? loc("휴지통이 비어 있습니다") : search.isEmpty ? loc("저장한 단어가 없습니다") : loc("찾는 단어가 없습니다")).foregroundStyle(.secondary) } }
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Picker("", selection: $showTrash) {
                            Text(loc("단어장 %d", notebook.active.count)).tag(false)
                            Text(loc("휴지통 %d", notebook.trashed.count)).tag(true)
                        }
                        .pickerStyle(.segmented).labelsHidden().fixedSize().id(model.language)
                        .stop("showTrash", stop, move: { showTrash = $0 > 0 }) { showTrash.toggle() }
                        Spacer()
                    }
                    HStack {
                        Button(showTrash ? loc("모두 되돌리기…") : loc("모두 휴지통으로…")) { asking = true }.disabled(shown.isEmpty).stop("all", stop) { asking = true }
                        Spacer()
                        Button(loc("CSV 내보내기"), action: export).disabled(notebook.active.isEmpty).stop("csv", stop, action: export)
                    }
                }
                .controlSize(.small).padding(8)
                // 여러 단어를 한꺼번에 옮길 때는 몇 개인지 알리고 확인받는다.
                .alert(showTrash ? loc("목록에 보이는 단어 %d개를 모두 단어장으로 되돌릴까요?", shown.count) : loc("목록에 보이는 단어 %d개를 모두 휴지통으로 옮길까요?", shown.count), isPresented: $asking) {
                    Button(showTrash ? loc("모두 되돌리기") : loc("모두 옮기기"), role: showTrash ? nil : .destructive) { notebook.setTrashed(shown.map(\.id), !showTrash) }.keyboardShortcut(.defaultAction)
                    Button(loc("취소"), role: .cancel) {}
                } message: { Text(search.isEmpty ? loc("나중에 다시 되돌릴 수 있습니다.") : loc("‘%@’(으)로 찾은 단어만 옮깁니다. 나중에 다시 되돌릴 수 있습니다.", search)) }
            }
            .frame(minWidth: 240, idealWidth: 300, maxWidth: 400)
            Group {
                if let n = shown.first(where: { $0.id == model.selectedNote }) { NoteDetail(note: n, model: model, notebook: notebook, stop: stop).id("\(n.id) \(n.trashedAt == nil)") } else {
                    Text(loc("단어를 고르면 뜻과 메모를 볼 수 있습니다")).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(minWidth: 280, maxWidth: .infinity)
        }
        .onReceive(model.tabKey) { stop.wrappedValue = KeyStops.next(order, from: stop.wrappedValue, by: $0) }
        // 목록에 들어왔는데 고른 단어가 없으면 첫 단어를 골라, 바로 화살표로 움직일 수 있게 한다.
        .onChange(of: stop.wrappedValue, initial: true) { _, id in if id == "list", !shown.contains(where: { $0.id == model.selectedNote }) { model.selectedNote = shown.first?.id } }
    }

    private func row(_ n: Note) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(n.title).fontWeight(.semibold)
                Spacer()
                if n.savedCount > 1 { Text(loc("%d회", n.savedCount)).font(.caption).foregroundStyle(.secondary).help(loc("다시 저장한 횟수")) }
            }
            Text(n.meaning).font(.callout).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(.vertical, 2)
    }

    private func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = loc("단어장.csv")
        panel.allowedContentTypes = [.commaSeparatedText]
        let csv = notebook.csv
        panel.begin { if $0 == .OK, let url = panel.url { try? csv.write(to: url, atomically: true, encoding: .utf8) } }
    }
}

struct NoteDetail: View {
    @State var note: Note
    @State private var asking = false
    @ObservedObject var model: AppModel
    @ObservedObject var notebook: Notebook
    let stop: StopFocus

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(note.title).font(.title2.bold()).textSelection(.enabled)
                Spacer()
                Text(note.createdAt.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: Language.locale))).foregroundStyle(.secondary)
            }
            field("meaning", loc("뜻"), $note.meaning, 90)
            field("example", loc("예문"), $note.example, 60)
            field("memo", loc("내 메모"), $note.memo, 110)
            HStack {
                Button(note.words.count > 1 ? loc("다시 비교하기") : loc("사전에서 보기")) { model.compare(note.words, origins: note.languages) }.stop("again", stop) { model.compare(note.words, origins: note.languages) }
                Spacer()
                if note.trashedAt == nil { Button(loc("휴지통으로 옮기기…")) { asking = true }.stop("trash", stop) { asking = true } } else { Button(loc("단어장으로 되돌리기")) { move(false) }.stop("trash", stop) { move(false) } }
            }
        }
        .padding(14)
        .alert(loc("‘%@’을(를) 휴지통으로 옮길까요?", note.title), isPresented: $asking) {
            Button(loc("옮기기"), role: .destructive) { move(true) }.keyboardShortcut(.defaultAction)
            Button(loc("취소"), role: .cancel) {}
        } message: { Text(loc("뜻과 메모도 함께 보관하며, 나중에 다시 되돌릴 수 있습니다.")) }
        // 글자마다 저장하지 않고 잠시 멈추면 저장한다.
        .task(id: note) { try? await Task.sleep(for: .milliseconds(500)); if !Task.isCancelled { notebook.update(note) } }
        .onDisappear { notebook.update(note) }
    }

    /// 옮기고 나면 이 화면이 사라지므로 목록으로 돌아간다.
    private func move(_ toTrash: Bool) {
        notebook.setTrashed(note.id, toTrash)
        DispatchQueue.main.async { stop.wrappedValue = "list" }
    }

    private func field(_ id: String, _ name: String, _ text: Binding<String>, _ height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).font(.caption).foregroundStyle(.secondary)
            TextEditor(text: text).font(.body).scrollContentBackground(.hidden).padding(6)
                .frame(minHeight: 40, idealHeight: height).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8)).accessibilityLabel(name)
                .focused(stop, equals: id).focusRing(stop.wrappedValue == id, radius: 10)
        }
    }
}

// MARK: - 설정

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var hotKeys: HotKeyCenter
    @ObservedObject var updates: Updates
    @ObservedObject var keyboard: ForcedKeyboard
    @ObservedObject var share: WordShare
    @ObservedObject var speaker: Speaker
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var loginProblem = ""
    @State private var autoCheck = false
    @State private var autoInstall = false
    @State private var reading: String?   // 펼쳐 둔 라이선스
    @AppStorage("splitLanguages") private var splitLanguages = false
    let stop: StopFocus

    private var order: [String] {
        var ids = hotKeys.current == nil ? ["hotkey"] : ["hotkey", "hotkeyClear"]
        ids += ["cloud", "keyboard", "language"] + (model.blocked == .off ? ["aiSettings"] : []) + ["tongue", "voice", "voiceTest", "voiceSettings", "wake"]
        ids += model.dictionaries.map { "dict-" + $0.id }
        ids += model.has(koID) ? choices.map { "also-" + $0.rawValue } : []
        ids += ["finder", "split"] + (share.isCloud ? [] : ["share"]) + ["login", "update", "autoCheck"]
        return ids + (autoCheck ? ["autoInstall"] : []) + ["changes", "license", "sparkle", "tabs"]
    }

    /// 사전 앱에서 체크해 둔 사전으로 찾을 수 있는 언어
    private var choices: [Foreign] { Foreign.allCases.filter { model.has($0.id) } }
    private func set(_ l: Foreign, _ on: Bool) { if on { model.wanted.insert(l) } else { model.wanted.remove(l) } }

    /// 고르기 칸을 화살표로 바꾼다.
    private func step<T: Equatable>(_ all: [T], _ now: T, _ by: Int) -> T { all.firstIndex(of: now).map { all[min(max($0 + by, 0), all.count - 1)] } ?? all.first ?? now }

    var body: some View {
        ScrollViewReader { scroll in
            form.onChange(of: stop.wrappedValue) { _, id in
                guard let id else { return }
                if id != reading { reading = nil }
                // 첫 자리로 돌아오면 위의 안내까지 보이게 맨 위로 올린다. 초점을 따라가는 기본 움직임이 끝난 다음에 해야 한다.
                DispatchQueue.main.async { withAnimation { if id == "hotkey" { scroll.scrollTo("top", anchor: .top) } else { scroll.scrollTo(id, anchor: .center) } } }
            }
            // 이미 그 자리에 있으면 초점이 바뀌지 않으므로, 메뉴에서 다시 골랐을 때 직접 옮긴다.
            .onChange(of: model.focusRequest) { showAbout(scroll) }.onAppear { showAbout(scroll) }
            .onChange(of: reading) { _, id in if let id { DispatchQueue.main.async { withAnimation { scroll.scrollTo(id, anchor: .top) } } } }
        }
            .onReceive(model.tabKey) { stop.wrappedValue = KeyStops.next(order, from: stop.wrappedValue, by: $0) }
    }

    /// 메뉴의 정보로 열었을 때. 화면 밖의 항목은 가까이 가야 만들어지므로, 초점이 놓일 때까지 잠깐씩 다시 옮긴다.
    private func showAbout(_ scroll: ScrollViewProxy, tries: Int = 20) {
        guard model.settingsStart == "changes" else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + (tries == 20 ? 0 : 0.05)) {
            guard model.settingsStart == "changes", model.tab == .settings else { return }
            withAnimation { scroll.scrollTo("changes", anchor: .center) }
            if stop.wrappedValue == "changes" || tries == 0 { return }
            stop.wrappedValue = "changes"
            showAbout(scroll, tries: tries - 1)
        }
    }

    private var form: some View {
        Form {
            if model.isFirstRun {
                Section(loc("시작하기")) {
                    Label(loc("언어와 키보드를 이 Mac의 설정에 맞췄습니다."), systemImage: "checkmark.circle.fill").id("top")
                    if model.selection.ids.isEmpty {
                        Label(loc("쓸 수 있는 사전이 없습니다. 사전 앱의 설정에서 영어 사전을 체크하면 내려받는 대로 여기에 나타납니다."), systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    } else { Label(loc("이 Mac에 있는 사전 %d개를 켰습니다.", model.selection.ids.count), systemImage: "checkmark.circle.fill") }
                    if share.isCloud { Label(loc("iCloud 동기화를 켰습니다. 원하지 않으면 아래에서 끄세요."), systemImage: "checkmark.circle.fill") }
                    if model.hasImported { Label(loc("다른 Mac에서 쓰던 설정을 가져왔습니다."), systemImage: "checkmark.circle.fill") }
                    Label(model.blocked?.text ?? loc("Apple AI가 단어의 차이를 설명합니다."), systemImage: model.blocked == nil ? "checkmark.circle.fill" : "info.circle")
                    Label(loc("검색창을 여는 단축키를 정하세요."), systemImage: hotKeys.current == nil ? "arrow.down.circle" : "checkmark.circle.fill").fontWeight(.semibold)
                    Text(hotKeys.current.map { loc("이제 어디서든 %@를 누르면 검색창이 열립니다.", $0.label) } ?? loc("↩를 누른 다음 쓰고 싶은 키를 누르세요. 단축키가 없어도 메뉴 막대의 macDIC 아이콘으로 쓸 수 있습니다.")).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section(loc("빠른 검색")) {
                LabeledContent(loc("열기·닫기 단축키")) { HotKeyRecorder(center: hotKeys, stop: stop).id(model.language) }.id(model.isFirstRun ? "hotkeyRow" : "top")
                if !hotKeys.message.isEmpty { Text(hotKeys.message).foregroundStyle(.red) }
                Text(loc("원하는 키를 직접 정하세요. 다른 앱이 같은 키를 쓰면 두 앱이 함께 반응할 수 있습니다. 그때는 다른 키로 바꾸세요.")).font(.caption).foregroundStyle(.secondary)
            }
            Section(loc("동기화")) {
                Toggle(loc("iCloud 동기화"), isOn: Binding { share.isCloud || share.isPreparing } set: { setCloud($0) }).disabled(share.isPreparing)
                    .stop("cloud", stop) { setCloud(!share.isCloud) }
                if share.isCloud || share.folder == nil { syncStatus }
                Text(loc("단어장을 iCloud Drive의 macDIC 폴더에도 저장해, 같은 Apple 계정을 쓰는 Mac끼리 맞춥니다. 끄면 이 Mac에만 저장하고 iCloud에 있던 파일은 그대로 둡니다. 설정은 새 Mac에서 처음 열 때 한 번 가져옵니다.")).font(.caption).foregroundStyle(.secondary)
            }
            Section(loc("검색창 키보드")) {
                Picker(loc("열 때 쓸 키보드"), selection: $keyboard.id) {
                    ForEach(keyboard.choices, id: \.id) { Text($0.name).tag($0.id) }
                }
                .stop("keyboard", stop, move: { keyboard.id = step(keyboard.choices.map(\.id), keyboard.id, $0) }) {}
                Text(loc("검색창이 열릴 때 이 키보드로 바꿉니다. 검색창 안에서는 자유롭게 바꿀 수 있고, 닫으면 원래 키보드로 돌아갑니다.")).font(.caption).foregroundStyle(.secondary)
            }
            Section(loc("언어")) {
                Picker(loc("화면 언어"), selection: $model.language) { ForEach(Language.allCases, id: \.self) { Text($0.name) } }
                    .stop("language", stop, move: { model.language = step(Language.allCases, model.language, $0) }) {}
                Text(loc("AI 설명도 이 언어로 씁니다. 사전 뜻은 사전에 적힌 그대로 보입니다.")).font(.caption).foregroundStyle(.secondary)
            }
            Section("Apple AI") {
                LabeledContent(loc("차이 설명과 단어 추천")) {
                    Text(model.blocked == nil ? loc("사용 가능") : model.blocked == .notReady ? loc("준비 중") : loc("사용할 수 없음"))
                    if model.blocked == .off { Button(loc("시스템 설정 열기"), action: openAISettings).stop("aiSettings", stop, action: openAISettings) }
                }
                Text(model.blocked.map { $0.text + " " + loc("사전 뜻 비교와 단어장은 그대로 쓸 수 있습니다.") } ?? loc("단어를 비교하면 차이를 설명하고, 쓰려는 문장에 맞는 단어를 골라 줍니다. 이 Mac 안에서 동작합니다.")).font(.caption).foregroundStyle(.secondary)
            }
            Section(loc("발음 듣기")) {
                Picker(loc("읽을 언어"), selection: $speaker.language) { ForEach(Tongue.allCases, id: \.self) { Text($0.name).tag($0) } }
                    .stop("tongue", stop, move: { speaker.language = step(Tongue.allCases, speaker.language, $0) }) {}
                Picker(loc("음성"), selection: $speaker.voice) { ForEach(voices, id: \.name) { Text($0.label).tag($0.name) } }
                    .stop("voice", stop, move: { speaker.voice = step(voices.map(\.name), speaker.voice, $0) }) {}
                LabeledContent(loc("소리 확인")) {
                    Button(loc("들어 보기"), action: tryVoice).stop("voiceTest", stop, action: tryVoice)
                    Button(loc("음성 내려받기…"), action: openVoiceSettings).stop("voiceSettings", stop, action: openVoiceSettings)
                }
                Text(speaker.voice == "system" && speaker.installed.system.isEmpty ? loc("지금 시스템 음성은 이 언어를 읽을 수 없어 자동으로 고른 음성을 씁니다.") : loc("macOS의 음성으로 한 언어만 읽습니다. 더 자연스러운 음성은 시스템 설정에서 시스템 음성 옆의 ⓘ를 눌러 받을 수 있습니다.") + (speaker.language == .en ? " " + loc("추천: Nathan(고품질)") : "")).font(.caption).foregroundStyle(.secondary)
                Toggle(loc("첫소리 잘림 방지"), isOn: $speaker.wakes).stop("wake", stop) { speaker.wakes.toggle() }
                Text(loc("스피커나 앰프가 조용할 때 저절로 쉬어 첫 단어의 앞이 잘리면 켜세요. 작은 소리를 먼저 보내 깨웁니다.")).font(.caption).foregroundStyle(.secondary)
            }
            .task(id: speaker.language) { await speaker.refresh() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await speaker.refresh() } }
            Section(loc("사용할 사전 (사전 앱에서 체크한 사전)")) {
                ForEach(model.dictionaries, id: \.id) { d in
                    Toggle(d.name, isOn: Binding { model.selection.ids.contains(d.id) } set: { model.setDictionary(d.id, on: $0) })
                        .stop("dict-" + d.id, stop) { model.setDictionary(d.id, on: !model.selection.ids.contains(d.id)) }
                }
                Text(loc("사전 앱의 설정에서 체크한 사전이 같은 순서로 나타납니다. 거기에서 체크를 끄면 여기에서도 사라집니다.")).font(.caption).foregroundStyle(.secondary)
            }
            if model.has(koID) {
                Section(loc("한국어로 찾을 때 함께 볼 언어")) {
                    ForEach(choices, id: \.self) { l in
                        Toggle(l.name, isOn: Binding { model.wanted.contains(l) } set: { set(l, $0) }).disabled(!model.canFind(l))
                            .stop("also-" + l.rawValue, stop) { if model.canFind(l) { set(l, !model.wanted.contains(l)) } }
                    }
                    if !choices.isEmpty {
                        Text(choices.allSatisfy(model.canFind) ? loc("macOS에는 한국어와 이 언어들을 바로 잇는 사전이 없어 영어를 거쳐 찾습니다. 뜻이 어긋날 수 있으니 그 언어 사전의 풀이를 함께 확인하세요.") : loc("위에서 뉴에이스 영한사전과 그 언어의 사전을 모두 켜야 쓸 수 있습니다.")).font(.caption).foregroundStyle(.secondary)
                    }
                    let others = Foreign.allCases.filter { !choices.contains($0) }.map(\.name)
                    if !others.isEmpty { Text(loc("사전 앱에서 영어와 짝을 이룬 사전을 체크하면 더 고를 수 있습니다: %@", others.joined(separator: ", "))).font(.caption).foregroundStyle(.secondary) }
                }
            }
            Section(loc("단어장")) {
                LabeledContent(loc("단어장 파일")) {
                    Text(shortPath(share.shownFile.deletingLastPathComponent())).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).frame(maxWidth: 320, alignment: .trailing)
                    Button(loc("Finder에서 보기"), action: showFile).stop("finder", stop, action: showFile)
                }
                Toggle(loc("언어별로 나눠 보기"), isOn: $splitLanguages).stop("split", stop) { splitLanguages.toggle() }
                if !share.isCloud {
                    LabeledContent(loc("다른 폴더로 맞추기")) {
                        if let folder = share.folder {
                            Text(shortPath(folder)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            Button(loc("공유 끄기")) { share.stop() }.stop("share", stop) { share.stop() }
                        } else { Button(loc("폴더 고르기…"), action: chooseFolder).stop("share", stop, action: chooseFolder) }
                    }
                    if share.folder != nil { syncStatus }
                    Text(loc("iCloud 대신 Dropbox 같은 폴더를 쓸 때 고르세요. 다른 Mac에서도 같은 폴더를 고르면 두 단어장이 합쳐지고, 그 뒤로 계속 맞춥니다.")).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section(loc("앱")) {
                Toggle(loc("로그인할 때 자동으로 열기"), isOn: $login).onChange(of: login) { _, on in
                    do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; loginProblem = "" } catch { loginProblem = error.localizedDescription }
                }
                .stop("login", stop) { login.toggle() }
                if !loginProblem.isEmpty { Text(loginProblem).foregroundStyle(.red) }
            }
            Section(loc("업데이트")) {
                LabeledContent(loc("지금 버전 %@", Updates.version)) {
                    Button(updates.found.map { loc("새 버전 %@ 설치…", $0) } ?? loc("지금 확인")) { updates.check() }.stop("update", stop) { updates.check() }
                }
                Toggle(loc("하루에 한 번 새 버전 확인"), isOn: $autoCheck).onChange(of: autoCheck) { _, on in if updates.updater.automaticallyChecksForUpdates != on { updates.updater.automaticallyChecksForUpdates = on } }
                    .stop("autoCheck", stop) { autoCheck.toggle() }
                Toggle(loc("새 버전을 자동으로 내려받아 설치"), isOn: $autoInstall).disabled(!autoCheck)
                    .onChange(of: autoInstall) { _, on in if updates.updater.automaticallyDownloadsUpdates != on { updates.updater.automaticallyDownloadsUpdates = on } }
                    .stop("autoInstall", stop) { autoInstall.toggle() }
            }
            Section(loc("정보")) {
                LabeledContent("macDIC " + Updates.version) { Text(Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String ?? "") }
                Text(loc("무료 오픈소스입니다. MIT 라이선스에 따라 누구나 쓰고, 고치고, 다시 배포할 수 있습니다. 사전 내용의 권리는 각 출판사에 있으며, macDIC은 Apple이나 사전 출판사와 관계가 없습니다.")).font(.caption).foregroundStyle(.secondary)
                reader("changes", loc("바뀐 점")) { changes }
                reader("license", loc("macDIC 라이선스 (MIT)")) { Text(License.text("LICENSE")).font(.caption) }
                reader("sparkle", loc("자동 업데이트에 쓰는 Sparkle의 라이선스")) { Text(License.text("Sparkle-LICENSE")).font(.caption) }
            }
        }
        .formStyle(.grouped)
        .onAppear { (autoCheck, autoInstall) = (updates.updater.automaticallyChecksForUpdates, updates.updater.automaticallyDownloadsUpdates) }
        .task {
            // 사전 앱에서 내려받는 대로 나타나도록 이 화면이 보이는 동안 계속 확인한다.
            await model.refreshDictionaries()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                if NSApp.windows.contains(where: { $0 is PanelWindow && $0.occlusionState.contains(.visible) }) { await model.refreshDictionaries() }
            }
        }
    }

    /// 고를 수 있는 음성. 골라 둔 음성이 지워졌어도 무엇을 골랐는지 보이게 한다.
    private var voices: [Voices.Voice] {
        let v = speaker.installed, now = speaker.voice
        let first = [Voices.Voice(name: "", label: v.auto.isEmpty ? loc("자동") : loc("자동: %@", v.auto)), Voices.Voice(name: "system", label: v.system.isEmpty ? loc("시스템 설정 따름") : loc("시스템 설정 따름: %@", v.system))]
        return first + v.all + (now.isEmpty || now == "system" || v.all.contains { $0.name == now } ? [] : [Voices.Voice(name: now, label: now)])
    }
    private func tryVoice() { speaker.say((speaker.language == .en ? ["words", "world", "serendipity"] : [speaker.language.hello]).map { Spoken(text: $0) }) }

    private var changes: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(ReleaseNotes.versions(language: Language.code), id: \.version) { v in
                Text(v.version).fontWeight(.semibold).padding(.top, 4)
                ForEach(v.items, id: \.self) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 6) { Text(verbatim: "•"); Text((try? AttributedString(markdown: item)) ?? AttributedString(item)) }
                }
            }
        }
    }

    /// 앱에 들어 있는 긴 글을 그 자리에서 펼친다. 펼친 동안에는 화살표로 글을 넘긴다.
    @ViewBuilder private func reader(_ id: String, _ title: String, @ViewBuilder _ text: () -> some View) -> some View {
        let isOpen = reading == id, toggle = { stop.wrappedValue = id; reading = isOpen ? nil : id }
        LabeledContent(title) {
            if isOpen { Text(loc("↑↓ 넘기기")).font(.caption) }
            Button(isOpen ? loc("접기") : loc("보기"), action: toggle)
                .stop(id, stop, move: isOpen ? { by in NSApp.windows.lazy.compactMap { $0 as? PanelWindow }.first?.scrollPage(CGFloat(by) * 0.4) } : nil, action: toggle)
        }
        if isOpen { text().textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
    }

    private func setCloud(_ on: Bool) { Task { await share.setCloud(on) } }

    @ViewBuilder private var syncStatus: some View {
        if !share.problem.isEmpty { Text(share.problem).foregroundStyle(.red) } else if let t = share.lastSync {
            Text(loc("마지막으로 맞춘 시각: %@", t.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: Language.locale)))).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func shortPath(_ url: URL) -> String {
        url.path.replacingOccurrences(of: WordShare.iCloudDrive.path, with: "iCloud Drive").replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~")
    }

    private func showFile() {
        let file = share.shownFile
        // 아직 단어를 담지 않아 파일이 없으면 폴더만 연다.
        if FileManager.default.fileExists(atPath: file.path) { NSWorkspace.shared.activateFileViewerSelecting([file]) } else { NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: file.deletingLastPathComponent().path) }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        (panel.canChooseDirectories, panel.canChooseFiles, panel.canCreateDirectories) = (true, false, true)
        panel.message = loc("두 Mac에서 같은 폴더를 고르세요. 그 안에 macDIC 폴더를 만들어 씁니다.")
        panel.prompt = loc("이 폴더 사용")
        panel.begin { if $0 == .OK, let url = panel.url { Task { await share.use(url) } } }
    }
}

/// 누른 키를 그대로 단축키로 받는 단추. Esc는 취소, ⌫는 지우기.
struct HotKeyRecorder: View {
    @ObservedObject var center: HotKeyCenter
    let stop: StopFocus
    @State private var monitor: Any?

    var body: some View {
        HStack {
            Button(monitor != nil ? loc("키를 누르세요 (Esc 취소)") : center.current?.label ?? loc("단축키 정하기")) { monitor == nil ? start() : finish() }
                .stop("hotkey", stop) { if monitor == nil { start() } }
                .accessibilityLabel(loc("빠른 검색 단축키")).accessibilityValue(center.current?.label ?? loc("없음"))
            if center.current != nil, monitor == nil { Button(loc("지우기")) { center.change(to: nil) }.stop("hotkeyClear", stop) { center.change(to: nil); stop.wrappedValue = "hotkey" } }
        }
        .onDisappear(perform: finish)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in finish() }
    }

    private func start() {
        center.suspend()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.isARepeat { return nil }   // 시작할 때 누른 ↩를 떼지 않은 경우
            let plain = event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
            if event.keyCode == 48, plain || event.modifierFlags.intersection([.command, .option, .control]).isEmpty { finish(); return event }   // Tab은 그만두고 다음 자리로 간다.
            if plain, event.keyCode == 53 { finish() } else if plain, event.keyCode == 51 { finish(); center.change(to: nil) } else if center.change(to: HotKey(event)) { finish() } else { center.suspend() }
            return nil
        }
    }

    private func finish() {
        guard let m = monitor else { return }
        NSEvent.removeMonitor(m)
        monitor = nil
        center.resume()
    }
}

// MARK: - 공용 부품

struct Chip: View {
    let text: String, on: Bool, action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text).font(.callout).padding(.horizontal, 8).padding(.vertical, 3)
                .background(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary), in: Capsule())
                .foregroundStyle(on ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 여러 단어를 한 자리로 묶는다. Tab은 묶음을 지나가고, 안에서는 화살표로 고른다.
struct ChipGroup: View {
    let id: String, focus: StopFocus, words: [String]
    let chosen: Set<String>   // 함수로 받으면 비교 단어가 바뀌어도 SwiftUI가 같은 것으로 보고 다시 그리지 않는다.
    let help: (String) -> String, toggle: (String) -> Void
    @State private var at = 0

    var body: some View {
        let now = min(at, words.count - 1)
        Flow(spacing: 6) {
            ForEach(Array(words.enumerated()), id: \.element) { i, w in
                Chip(text: w, on: chosen.contains(w.lowercased())) { at = i; toggle(w) }.help(help(w)).focusRing(focus.wrappedValue == id && i == now, radius: 14)
            }
        }
        .stop(id, focus, ring: false, move: { at = min(max(now + $0, 0), words.count - 1) }) { if words.indices.contains(now) { toggle(words[now]) } }
    }
}

/// 폭에 맞춰 줄을 바꾸는 배치
struct Flow: Layout {
    var spacing: CGFloat = 6
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(proposal.width ?? .infinity, subviews).size }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, place(bounds.width, subviews).points) { v.place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: ProposedViewSize(width: bounds.width, height: nil)) }
    }
    private func place(_ width: CGFloat, _ subviews: Subviews) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + s.width > width { (x, y, line) = (0, y + line + spacing, 0) }
            points.append(CGPoint(x: x, y: y))
            (x, line, widest) = (x + s.width + spacing, max(line, s.height), max(widest, x + s.width))
        }
        return (points, CGSize(width: widest, height: y + line))
    }
}

import AppKit
import os
import SwiftUI

@main enum Main {
    @MainActor static func main() {
        if CommandLine.arguments.contains(Dictionaries.listArgument) { Dictionaries.printStatus(); return }
        if CommandLine.arguments.contains(SpeechHelper.listArgument) { SpeechHelper.printVoices(); return }
        if CommandLine.arguments.contains(SpeechHelper.argument) { SpeechHelper.serve(); return }
        let app = NSApplication.shared, delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel(folder: AppDelegate.dataFolder, drive: ProcessInfo.processInfo.environment["MACDIC_DATA"] == nil ? WordShare.iCloudDrive : nil)
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var window: NSWindow?
    private var placed: NSRect?   // 검색창 자리에 맞춰 연 큰 창의 위치
    private var moved: Any?
    private var isWaitingFront = false   // 앱이 앞으로 나오기를 기다리는 중
    private let log = Logger(subsystem: "com.beret21.macdic", category: "window")
    private lazy var quick: QuickPanel = {
        let q = QuickModel(app: model)
        q.onOpen = { [weak self] tab in
            self?.isWaitingFront = true   // 검색창이 닫히며 오는 비활성 알림에 키보드를 되돌리지 않게 한다.
            self?.quick.orderOut(nil)
            self?.model.tab = tab
            self?.show(fromQuick: true)
        }
        let panel = QuickPanel(model: q, notebook: model.notebook)
        // 큰 창에서 돌아온 검색창을 닫으면 이 앱에 남은 창이 없으므로 쓰던 앱으로 돌아간다.
        panel.onDismiss = { [weak self] in if let self, isFront, window?.isVisible != true { NSApp.hide(nil) } }
        return panel
    }()

    /// 단어장과 설정 위치. 시험할 때는 MACDIC_DATA로 바꾼다.
    static var dataFolder: URL { setup.folder }
    /// 자료 폴더가 없으면 처음 실행한 것이다.
    private static let setup: (folder: URL, isFirst: Bool) = {
        let fm = FileManager.default, env = ProcessInfo.processInfo.environment
        let folder = env["MACDIC_DATA"].map { URL(fileURLWithPath: $0) } ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/macDIC")
        let isFirst = !fm.fileExists(atPath: folder.path)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        return (folder, isFirst)
    }()

    func applicationWillFinishLaunching(_ note: Notification) {
        NSApp.mainMenu = makeMenu()
        setIcon()
        status.button?.toolTip = "macDIC"
        status.button?.target = self
        status.button?.action = #selector(clicked)
        status.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        model.onSaved = { [weak self] in self?.flash() }
        model.hotKeys.onPress = { [weak self] in self?.openQuick() }
        model.onLanguage = { [weak self] in NSApp.mainMenu = self?.makeMenu() }
        model.updates.onFound = { [weak self] in self?.setIcon() }
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        model.updates.start()
        model.share.start()
        // 메뉴 막대 앱은 아이콘만 보여 무엇을 할지 알기 어렵다. 처음 실행하면 준비된 내용과 남은 할 일을 보여 준다.
        if Self.setup.isFirst { Task { await model.prepareFirstRun(); openSettings(); await model.startCloud() } }
    }

    func applicationDidBecomeActive(_ note: Notification) {
        if isWaitingFront, isFront { takeFocus() }
        model.share.schedule(after: 0)
        model.refreshAI()
        Task { await model.refreshDictionaries() }
    }
    func applicationDidResignActive(_ note: Notification) { if !isWaitingFront { model.keyboard.end() } }
    func applicationWillTerminate(_ note: Notification) { model.keyboard.end() }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !isWaitingFront { show() }   // 아래 show()가 스스로 보낸 요청이면 앞으로 나온 뒤에 처리한다.
        return false
    }

    /// 이름을 주지 않으면 평소 아이콘. 새 버전이 있으면 내려받기 모양으로 바꿔 조용히 알린다.
    private func setIcon(_ name: String? = nil) {
        let symbol = name ?? (model.updates.found == nil ? nil : "arrow.down.circle")
        status.button?.image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: "macDIC") } ?? Icon.menuBar
    }

    /// 창을 열지 않고 저장했을 때 메뉴 막대 아이콘으로 알린다.
    private func flash() {
        setIcon("checkmark.circle.fill")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.setIcon() }
    }

    @objc private func clicked() {
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            let menu = makeStatusMenu()
            status.menu = menu
            status.button?.performClick(nil)
            status.menu = nil
        } else {
            // 열린 검색창은 아이콘을 누르는 순간 먼저 사라질 수 있다. 그때 다시 열면 닫을 수 없으므로 닫은 것으로 본다.
            let isClosing = quick.wasJustLeft
            // 메뉴 막대가 클릭 처리를 마친 다음에 열어야 검색창이 키보드 입력을 받는다.
            DispatchQueue.main.async { [self] in if isClosing { quick.onDismiss() } else { openQuick() } }
        }
    }

    private func makeStatusMenu() -> NSMenu {
        func item(_ title: String, _ action: Selector) -> NSMenuItem { let i = NSMenuItem(title: title, action: action, keyEquivalent: ""); i.target = self; return i }
        func parent(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            i.submenu = NSMenu(title: title)
            i.submenu?.items = items
            return i
        }
        let languages = Language.allCases.map { l in
            let i = item(l.name, #selector(chooseLanguage))
            (i.representedObject, i.state) = (l.rawValue, l == model.language ? .on : .off)
            return i
        }
        let keyboards = model.keyboard.choices.map { k in
            let i = item(k.1, #selector(chooseKeyboard))
            (i.representedObject, i.state) = (k.0, k.0 == model.keyboard.id ? .on : .off)
            return i
        }
        let menu = NSMenu()
        menu.items += [
            item(loc("빠른 검색"), #selector(openQuick)),
            item(loc("찾기·비교"), #selector(openCompare)),
            item(loc("단어장"), #selector(openNotebook)),
            parent(loc("설정"), [
                item(loc("설정 열기…"), #selector(openSettings)),
                .separator(),
                item(model.hotKeys.current.map { loc("단축키 바꾸기 (지금 %@)…", $0.label) } ?? loc("단축키 정하기…"), #selector(openShortcut)),
                parent(loc("검색창 키보드"), keyboards),
                parent(loc("언어"), languages),
            ]),
            .separator(),
        ]
        // 새 버전이 있으면 같은 자리에서 글, 그림, 표시가 함께 바뀌어 눈에 띈다.
        let update = item(model.updates.found.map { loc("새 버전 %@ 설치…", $0) } ?? loc("업데이트 확인…"), #selector(checkForUpdates))
        if model.updates.found != nil {
            update.image = NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: nil)?.withSymbolConfiguration(.init(paletteColors: [.white, .systemBlue]))
            update.badge = NSMenuItemBadge(string: "NEW")
        }
        menu.addItem(update)
        menu.addItem(item(loc("macDIC 정보"), #selector(openAbout)))
        menu.addItem(withTitle: "macDIC " + Updates.version, action: nil, keyEquivalent: "")   // 누를 수 없는 회색 줄
        menu.addItem(withTitle: loc("macDIC 종료"), action: #selector(NSApplication.terminate), keyEquivalent: "q")
        return menu
    }

    /// 창을 닫고 쓰던 앱으로 돌아간다. 숨기기만 하면 다음에 검색창을 열 때 이 창도 함께 나온다.
    private func closeWindow() {
        keepPlace()
        window?.orderOut(nil)
        NSApp.hide(nil)
    }

    /// Esc는 한 단계 뒤로 간다. 검색창에서 왔으면 검색창으로, 아니면 쓰던 앱으로.
    private func goBack() {
        guard model.isFromQuick else { closeWindow(); return }
        model.isFromQuick = false
        keepPlace()
        quick.resume()   // 검색창을 먼저 띄워야 창이 하나도 없는 순간이 생기지 않는다.
        window?.orderOut(nil)
    }

    @objc private func openQuick() {
        quick.toggle()
        Task { await model.refreshDictionaries(after: 60) }
    }
    @objc private func openCompare() { model.tab = .compare; show() }
    @objc private func openNotebook() { model.tab = .notebook; show() }
    @objc private func openSettings() { model.tab = .settings; show() }
    @objc private func openAbout() { model.openAbout(); show() }
    @objc private func find() { model.findKey.send() }
    @objc private func listen() { model.sayCards() }
    @objc private func openShortcut() { openSettings() }   // 같은 동작을 쓰면 macOS가 톱니바퀴 그림을 두 번 붙인다.
    @objc private func checkForUpdates() { NSApp.activate(); model.updates.check() }
    @objc private func chooseKeyboard(_ item: NSMenuItem) { (item.representedObject as? String).map { model.keyboard.id = $0 } }
    @objc private func chooseLanguage(_ item: NSMenuItem) { (item.representedObject as? String).flatMap(Language.init).map { model.language = $0 } }

    private func show(fromQuick: Bool = false) {
        model.isFromQuick = fromQuick || (model.isFromQuick && window?.isVisible == true)   // 창 안에서 화면만 바꾼 경우에는 그대로 둔다.
        if window == nil {
            let w = PanelWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 640), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
            w.title = "macDIC"
            w.onTab = { [model] in model.tabKey.send($0) }
            w.onEscape = { [weak self] in self?.goBack() }
            let host = NSHostingController(rootView: RootView(model: model, notebook: model.notebook))
            host.sizingOptions = [.minSize]   // 내용 길이에 따라 창 크기가 바뀌지 않게 한다.
            w.contentViewController = host
            w.setContentSize(NSSize(width: 820, height: 640))
            w.contentMinSize = NSSize(width: 560, height: 420)
            w.isReleasedWhenClosed = false
            w.collectionBehavior = [.moveToActiveSpace]
            w.setFrameAutosaveName("main")   // 크기를 기억한다. 자리는 아래에서 검색창에 맞춘다.
            window = w
            moved = NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: w, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if NSEvent.pressedMouseButtons & 1 != 0 { self?.keepPlace() } }   // 끌어서 옮긴 경우만
            }
        }
        if !fromQuick, window?.isVisible != true { quick.goHome() }
        if fromQuick || window?.isVisible != true { placeAtQuick() }
        if isFront { takeFocus(); return }
        // 창은 다른 앱 위에 보이게만 해 두고, 앱이 앞으로 나온 다음에 쓰는 창으로 지정한다.
        // 먼저 지정하면 앞으로 나온 뒤에도 신호등 단추가 꺼진 채로 남는다.
        isWaitingFront = true
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        window?.orderFrontRegardless()
        askFront()
        checkFocus()
    }

    /// 큰 창을 검색창이 있던 모니터의 같은 자리에 둔다. 크기는 쓰던 그대로다.
    private func placeAtQuick() {
        let spot = NSPoint(x: quick.frame.midX, y: quick.frame.maxY - 40)   // 목록이 길어도 달라지지 않는 입력칸 자리
        guard let window, !window.styleMask.contains(.fullScreen), let area = NSScreen.screens.first(where: { $0.frame.contains(spot) })?.visibleFrame else { return }
        window.setFrame(QuickPanel.windowFrame(size: window.frame.size, for: quick.frame, in: area), display: true)
        placed = window.frame
    }

    /// 큰 창을 옮겼으면 검색창도 같은 자리로 옮기고 기억한다. 크기만 바꾼 것은 옮긴 것으로 보지 않는다.
    private func keepPlace() {
        guard let window, let placed, !window.inLiveResize, !window.styleMask.contains(.fullScreen), QuickPanel.isMoved(placed, window.frame), let screen = window.screen,
              NSScreen.screens.contains(where: { $0.frame.intersects(placed) }) else { return }   // 모니터가 빠져 macOS가 옮긴 창은 기억하지 않는다.
        self.placed = window.frame
        quick.follow(window.frame, on: screen)
    }

    /// 시스템이 보기에 이 앱이 맨 앞인지. NSApp.isActive는 검색창만 떠 있어도 true가 되므로 믿을 수 없다.
    private var isFront: Bool { NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier }

    /// 다른 앱을 쓰던 중이면 activate()를 받아 주지 않으므로, 앱 열기 기능으로 앞으로 보내 달라고 한다.
    private func askFront() {
        let options = NSWorkspace.OpenConfiguration()
        options.activates = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: options)
    }

    private func takeFocus() {
        isWaitingFront = false
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
        model.focusRequest += 1
        if let window, model.tab == .compare, model.input.hasSuffix(", ") { Self.moveCursorToEnd(in: window, of: model.input) }
        record("takeFocus")
    }

    /// 앞으로 나올 때까지 지켜본다. 나왔는데 창이 꺼져 있으면 바로잡고, 나오지 못하면 한 번 더 부탁한다.
    private func checkFocus(_ tries: Int = 12) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self, let window, window.isVisible else { self?.isWaitingFront = false; return }
            if isFront, NSApp.isActive, window.isKeyWindow, window.isMainWindow, !isWaitingFront { record("ready"); return }
            record("check \(tries)")
            if isFront { if !NSApp.isActive { NSApp.activate() }; takeFocus() } else if tries == 6 { askFront() }
            if tries > 0 { checkFocus(tries - 1); return }
            isWaitingFront = false
            if !isFront { model.keyboard.end() }
        }
    }

    private func record(_ step: String) {
        log.notice("\(step, privacy: .public) front=\(self.isFront) active=\(NSApp.isActive) key=\(self.window?.isKeyWindow == true) main=\(self.window?.isMainWindow == true) visible=\(self.window?.isVisible == true)")
    }

    /// 입력칸에 커서가 놓이면 전체가 선택되므로, 이어서 입력할 수 있게 끝으로 옮긴다. 화면이 준비될 때까지 잠깐씩 기다린다.
    static func moveCursorToEnd(in window: NSWindow, of text: String, tries: Int = 25) {
        if let editor = window.firstResponder as? NSTextView, editor.string == text, editor.selectedRange().length > 0 || tries < 25 {
            editor.setSelectedRange(NSRange(location: text.utf16.count, length: 0))
            if tries < 24 { return }
        }
        if tries > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { moveCursorToEnd(in: window, of: text, tries: tries - 1) } }
    }

    /// 메뉴 막대 앱이라도 메뉴가 있어야 입력칸에서 복사·붙여넣기 단축키가 동작한다.
    func makeMenu() -> NSMenu {
        func sub(_ title: String, _ items: [(String, Selector, String)]) -> NSMenuItem {
            let item = NSMenuItem(), menu = NSMenu(title: title)
            items.forEach { menu.addItem(withTitle: $0.0, action: $0.1, keyEquivalent: $0.2) }
            item.submenu = menu
            return item
        }
        let main = NSMenu()
        main.addItem(sub("macDIC", [(loc("macDIC 종료"), #selector(NSApplication.terminate), "q")]))
        main.addItem(sub(loc("편집"), [(loc("실행 취소"), Selector(("undo:")), "z"), (loc("다시 실행"), Selector(("redo:")), "Z"), (loc("오려두기"), #selector(NSText.cut), "x"),
                                (loc("복사"), #selector(NSText.copy), "c"), (loc("붙여넣기"), #selector(NSText.paste), "v"), (loc("모두 선택"), #selector(NSText.selectAll), "a")]))
        main.addItem(sub(loc("보기"), [(loc("찾기·비교"), #selector(openCompare), "1"), (loc("단어장"), #selector(openNotebook), "2"), (loc("설정"), #selector(openSettings), "3"),
                                (loc("설정 열기…"), #selector(openShortcut), ","), (loc("찾기"), #selector(find), "f"), (loc("발음 듣기"), #selector(listen), "l")]))
        main.addItem(sub(loc("윈도우"), [(loc("닫기"), #selector(NSWindow.performClose), "w")]))
        return main
    }
}

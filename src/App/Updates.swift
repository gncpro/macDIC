import Sparkle

/// 새 버전 확인과 설치. 하루에 한 번 확인하고, 찾으면 창을 띄우는 대신 메뉴 막대 아이콘과 메뉴로 알린다.
@MainActor final class Updates: NSObject, ObservableObject, SPUStandardUserDriverDelegate {
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-"
    @Published private(set) var found: String?   // 설치를 기다리는 새 버전
    var onFound: () -> Void = {}
    private lazy var controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)
    var updater: SPUUpdater { controller.updater }

    func start() { controller.startUpdater() }
    func check() { controller.checkForUpdates(nil) }

    private func set(_ version: String?) { found = version; onFound() }

    // 쓰던 앱을 방해하지 않도록, 사용자가 직접 확인할 때만 Sparkle이 창을 띄운다.
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }
    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool { false }
    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        let version = update.displayVersionString
        if !handleShowingUpdate { MainActor.assumeIsolated { set(version) } }
    }
    nonisolated func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { MainActor.assumeIsolated { set(nil) } }
    /// 업데이트 창에는 쓰는 언어로, 지금 버전보다 새로운 내용만 보인다.
    nonisolated func standardUserDriverWillShowReleaseNotesText(_ text: NSAttributedString, forUpdate update: SUAppcastItem, withBundleDisplayVersion installed: String, bundleVersion: String) -> NSAttributedString? {
        ReleaseNotes.trimmed(text, after: installed, language: Language.code)
    }
    nonisolated func standardUserDriverWillFinishUpdateSession() { MainActor.assumeIsolated { set(nil) } }
}

import Foundation
import IOKit

/// 새 Mac에서 처음 열 때 시작값으로 쓰는 설정. 그 뒤로는 Mac마다 따로 바꾼다.
/// 키보드, 창 자리, 로그인할 때 열기처럼 Mac마다 다른 것은 넣지 않는다.
struct SharedSettings: Codable, Equatable {
    var language: String, hotKey: HotKey?, splitLanguages: Bool, dictionaries: [String]
    var koreanToJapanese: Bool? = nil   // 이전 버전이 쓴 파일에는 없다.
    var alsoLanguages: [String]? = nil
}

/// 다른 Mac과 단어장 공유. 기본은 iCloud Drive이고, Dropbox처럼 동기화되는 다른 폴더도 쓸 수 있다.
/// Mac마다 자기 파일 하나만 쓰고 남의 파일은 읽기만 하므로, 두 Mac이 동시에 저장해도 서로 덮어쓰지 않는다.
@MainActor final class WordShare: ObservableObject {
    @Published private(set) var folder: URL?
    @Published private(set) var problem = ""
    @Published private(set) var lastSync: Date?
    @Published private(set) var isPreparing = false   // macOS가 접근을 허용할지 묻는 동안
    var settings: () -> SharedSettings? = { nil }
    private let notebook: Notebook, defaults: UserDefaults, device: String, drive: URL, isDriveOn: () -> Bool
    private var written: Data?, work: Task<Void, Never>?, timer: Timer?
    private static let folderKey = "sharedFolder", deviceKey = "deviceID", machineKey = "deviceMachine"
    nonisolated private static let prefix = "macDIC-words-", settingsPrefix = "macDIC-settings-"
    nonisolated static let iCloudDrive = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")

    init(notebook: Notebook, defaults: UserDefaults = .standard, drive: URL, isDriveOn: (() -> Bool)? = nil, machine: String = WordShare.machine) {
        (self.notebook, self.defaults, self.drive) = (notebook, defaults, drive)
        self.isDriveOn = isDriveOn ?? { (drive != Self.iCloudDrive || FileManager.default.ubiquityIdentityToken != nil) && FileManager.default.fileExists(atPath: drive.path) }
        // 설정을 통째로 새 Mac에 옮기면 번호까지 같아져 두 Mac이 한 파일에 쓰게 된다. 기계가 다르면 번호를 새로 만든다.
        let isMoved = defaults.string(forKey: Self.machineKey).map { $0 != machine } ?? false
        device = (isMoved ? nil : defaults.string(forKey: Self.deviceKey)) ?? UUID().uuidString
        defaults.set(device, forKey: Self.deviceKey)
        defaults.set(machine, forKey: Self.machineKey)
        folder = defaults.string(forKey: Self.folderKey).map { URL(fileURLWithPath: $0) }
        notebook.onSave = { [weak self] in self?.schedule() }
    }

    func start() {
        guard folder != nil else { return }
        schedule(after: 0)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.schedule(after: 0) } }
    }

    // MARK: iCloud 동기화

    var isCloudAvailable: Bool { isDriveOn() }
    var isCloud: Bool { folder?.path == drive.appendingPathComponent("macDIC").path }

    /// Finder에서 보여 줄 단어장. 맞추는 중이면 공유 폴더에 있는 이 Mac의 파일, 아직 없거나 꺼져 있으면 이 Mac에만 있는 원본.
    var shownFile: URL {
        guard let folder, FileManager.default.fileExists(atPath: mine(in: folder).path) else { return notebook.file }
        return mine(in: folder)
    }
    private func mine(in folder: URL) -> URL { folder.appendingPathComponent(Self.prefix + device + ".json") }

    func setCloud(_ on: Bool) async {
        guard on else { if isCloud { stop() }; return }
        guard isCloudAvailable else { problem = loc("iCloud Drive가 꺼져 있습니다. 시스템 설정의 Apple 계정에서 iCloud Drive를 켠 다음 다시 켜 주세요."); return }
        await use(drive)
    }

    /// 다른 Mac이 남긴 설정 가운데 가장 나중에 바뀐 것
    func settingsFromOthers() async -> SharedSettings? {
        guard let folder else { return nil }
        let mine = Self.settingsPrefix + device + ".json"
        return await Task.detached {
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            func date(_ f: URL) -> Date { (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast }
            return files.filter { $0.lastPathComponent.hasPrefix(Self.settingsPrefix) && $0.lastPathComponent != mine }.sorted { date($0) > date($1) }
                .lazy.compactMap { Self.load($0).flatMap { try? JSONDecoder().decode(SharedSettings.self, from: $0) } }.first
        }.value
    }

    /// 고른 폴더 안에 macDIC 폴더를 만들어 쓴다. 합치기 전의 단어장은 Backups에 남긴다.
    func use(_ chosen: URL) async {
        guard !isPreparing else { return }
        let target = chosen.lastPathComponent == "macDIC" ? chosen : chosen.appendingPathComponent("macDIC")
        isPreparing = true
        defer { isPreparing = false }
        do {
            // macOS가 허용할지 묻는 동안 화면이 멈추지 않게 따로 처리한다. 읽기까지 되는지 함께 본다.
            try await Task.detached {
                try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
                _ = try FileManager.default.contentsOfDirectory(atPath: target.path)
            }.value
            try notebook.backUp(as: "before-share")
        } catch { problem = Self.explain(error, loc("이 폴더를 쓸 수 없습니다: %@", error.localizedDescription)); return }
        (folder, problem, written) = (target, "", nil)
        defaults.set(target.path, forKey: Self.folderKey)
        start()
    }

    /// 공유를 끈다. 이 Mac의 단어장과 공유 폴더의 파일은 그대로 둔다.
    func stop() {
        work?.cancel(); timer?.invalidate()
        (folder, problem, lastSync) = (nil, "", nil)
        defaults.removeObject(forKey: Self.folderKey)
    }

    func schedule(after seconds: Double = 1) {
        guard folder != nil else { return }
        work?.cancel()
        work = Task { try? await Task.sleep(for: .seconds(seconds)); if !Task.isCancelled { await sync() } }
    }

    /// 다른 Mac의 단어를 먼저 합치고, 그 결과를 이 Mac의 파일로 내보낸다.
    func sync() async {
        guard let folder, notebook.problem == nil else { return }
        if isCloud, !isCloudAvailable { problem = loc("iCloud Drive가 꺼져 있어 이 Mac에만 저장합니다. 다시 켜면 이어서 맞춥니다."); return }
        let mine = mine(in: folder)
        // 처음 한 번은 이 Mac이 전에 올린 파일도 합친다. 이 Mac의 단어장이 사라졌을 때 빈 내용으로 덮어쓰지 않게 한다.
        let skip = written == nil ? nil : mine.lastPathComponent
        do {
            let others = try await Task.detached { try Self.read(folder, except: skip) }.value
            guard self.folder == folder else { return }
            others.forEach { notebook.merge($0) }
            let data = try Notebook.encode(notebook.notes)
            if data != written {
                try await Task.detached { try Self.write(data, to: mine) }.value
                written = data
            }
            if let now = settings() {
                let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                let data = try encoder.encode(now), file = folder.appendingPathComponent(Self.settingsPrefix + device + ".json")
                try await Task.detached { if Self.load(file) != data { try Self.write(data, to: file) } }.value   // 같은 내용이면 바뀐 날짜를 그대로 둔다.
            }
            guard self.folder == folder else { return }
            (problem, lastSync) = ("", Date())
        } catch { problem = Self.explain(error, loc("단어장을 공유하지 못했습니다: %@", error.localizedDescription)) }
    }

    private static func explain(_ error: Error, _ usual: String) -> String {
        let e = error as NSError, under = e.userInfo[NSUnderlyingErrorKey] as? NSError
        let isDenied = [e, under].compactMap { $0 }.contains { ($0.domain == NSCocoaErrorDomain && [NSFileReadNoPermissionError, NSFileWriteNoPermissionError].contains($0.code)) || ($0.domain == NSPOSIXErrorDomain && [Int(EPERM), Int(EACCES)].contains($0.code)) }
        return isDenied ? loc("macOS가 이 폴더에 접근하는 것을 막았습니다. 단어장은 이 Mac에 그대로 저장됩니다. 시스템 설정의 ‘개인정보 보호 및 보안’에서 macDIC을 허용했는지 확인하세요.") : usual
    }

    /// 이 Mac의 고유 번호. 밖으로 내보내지 않고 설정이 다른 Mac으로 옮겨졌는지 볼 때만 쓴다.
    nonisolated static var machine: String {
        let s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        defer { IOObjectRelease(s) }
        return IORegistryEntryCreateCFProperty(s, kIOPlatformUUIDKey as CFString, nil, 0)?.takeRetainedValue() as? String ?? ""
    }

    /// 아직 내려받지 않은 iCloud 파일은 coordinate가 내려받은 뒤에 읽는다. 읽지 못한 파일은 건너뛰고 다음에 다시 본다.
    nonisolated private static func read(_ folder: URL, except mine: String?) throws -> [[Note]] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix(prefix) && $0.pathExtension == "json" && $0.lastPathComponent != mine }
            .compactMap { load($0).flatMap { try? Notebook.decode($0) } }
    }

    nonisolated private static func load(_ file: URL) -> Data? {
        var data: Data?
        NSFileCoordinator().coordinate(readingItemAt: file, error: nil) { data = try? Data(contentsOf: $0) }
        return data
    }

    nonisolated private static func write(_ data: Data, to file: URL) throws {
        var failure: NSError?, thrown: Error?
        NSFileCoordinator().coordinate(writingItemAt: file, options: .forReplacing, error: &failure) { url in
            do { try data.write(to: url, options: .atomic) } catch { thrown = error }
        }
        if let e = failure ?? thrown { throw e }
    }
}

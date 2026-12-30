import AppKit
import AVFoundation

/// 단어를 고른 언어 하나로 읽어 준다. 음성은 메모리를 많이 쓰므로(Nathan 약 170MB) 앱이 직접 읽지 않고,
/// 자기 자신을 `--speak`로 하나 더 실행해 맡긴다. 1분 동안 쓰지 않으면 그 프로그램이 끝나며 메모리를 돌려준다.
@MainActor final class Speaker: ObservableObject {
    /// 읽을 언어. 바꾸면 음성은 그 언어에 맞춰 자동으로 고른다.
    @Published var language = UserDefaults.standard.string(forKey: "speechLanguage").flatMap(Tongue.init) ?? .en { didSet { if language != oldValue { UserDefaults.standard.set(language.rawValue, forKey: "speechLanguage"); voice = ""; stop() } } }
    /// 읽을 음성: ""는 자동, system은 macOS의 시스템 음성, 나머지는 음성 이름
    @Published var voice = UserDefaults.standard.string(forKey: "speechVoice") ?? "" { didSet { UserDefaults.standard.set(voice, forKey: "speechVoice"); if voice != oldValue { stop() } } }
    /// 조용하면 쉬었다가 소리가 들어와야 켜지는 스피커와 앰프에서 첫 단어가 잘리지 않게, 작은 소리를 먼저 보낸다.
    @Published var wakes = UserDefaults.standard.bool(forKey: "speechWake") { didSet { UserDefaults.standard.set(wakes, forKey: "speechWake") } }
    @Published private(set) var installed = Voices()
    var send: ((SpeechRequest) -> Void)?   // 시험할 때 소리 대신 받는 곳
    private var helper: Process?, input: FileHandle?

    func say(_ items: [Spoken]) {
        guard !items.isEmpty else { return }
        let request = SpeechRequest(items: items, language: language, voice: voice, wakes: wakes)
        if let send { send(request); return }
        guard let line = try? JSONEncoder().encode(request) + Data("\n".utf8) else { return }
        // 도우미가 막 끝난 참이면 한 번 더 띄운다.
        for _ in 0..<2 {
            if helper?.isRunning != true { start() }
            if let input, (try? input.write(contentsOf: line)) != nil { return }
            helper = nil
        }
        NSSound.beep()
    }

    private func start() {
        let task = Process(), pipe = Pipe()
        (task.executableURL, task.arguments, task.standardInput, task.standardOutput, task.standardError) = (Bundle.main.executableURL, [SpeechHelper.argument], pipe, FileHandle.nullDevice, FileHandle.nullDevice)
        task.terminationHandler = { if $0.terminationStatus != 0 { DispatchQueue.main.async { NSSound.beep() } } }
        guard (try? task.run()) != nil else { (helper, input) = (nil, nil); return }
        (helper, input) = (task, pipe.fileHandleForWriting)
        _ = fcntl(pipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)   // 끝난 도우미에 써도 앱이 함께 죽지 않게 한다.
    }

    /// 언어나 음성을 바꾸면 이전 음성이 메모리에 쌓이지 않게 도우미를 끝낸다. 입력을 닫으면 스스로 끝난다.
    private func stop() {
        try? input?.close()
        (helper, input) = (nil, nil)
    }

    /// 이 Mac에 있는 음성을 다시 알아본다. 이것도 메모리가 남지 않게 따로 실행한다.
    func refresh() async {
        let language = language
        let data = await Task.detached(priority: .utility) { () -> Data? in
            let task = Process(), out = Pipe()
            (task.executableURL, task.arguments, task.standardOutput, task.standardError) = (Bundle.main.executableURL, [SpeechHelper.listArgument, language.rawValue], out, FileHandle.nullDevice)
            guard (try? task.run()) != nil else { return nil }
            DispatchQueue.global().asyncAfter(deadline: .now() + 10) { if task.isRunning { task.terminate() } }
            return out.fileHandleForReading.readDataToEndOfFile()
        }.value
        if let now = data.flatMap({ try? JSONDecoder().decode(Voices.self, from: $0) }), now != installed, language == self.language { installed = now }
    }
}

extension Tongue {
    var name: String { switch self { case .en: loc("영어 (미국)"); case .ko: loc("한국어"); case .ja: loc("일본어"); case .fr: loc("프랑스어") } }
    var hello: String { switch self { case .en: "hello"; case .ko: "안녕하세요"; case .ja: "こんにちは"; case .fr: "bonjour" } }
}

struct SpeechRequest: Codable, Equatable { var items: [Spoken], language = Tongue.en, voice = "", wakes = false, file: String? = nil }   // file: 소리 내지 않고 저장할 곳(시험용)

/// 고를 수 있는 음성. 이름은 음성마다 바뀌지 않는 것(Nathan), label은 화면에 보일 것(Nathan(고품질))
struct Voices: Codable, Equatable {
    struct Voice: Codable, Equatable { let name: String, label: String }
    var all: [Voice] = [], auto = "", system = ""   // auto: 자동으로 고른 음성, system: 지금의 시스템 음성. 읽을 언어와 다르면 빈 글

    static func name(_ v: AVSpeechSynthesisVoice) -> String { v.identifier.split(separator: ".").last.map(String.init) ?? v.name }

    /// 이름마다 가장 좋은 품질 하나씩, 품질이 좋은 것부터. ID는 macOS가 음성을 새로 받으면 바뀌므로 이름으로 찾는다.
    static func installed(_ language: Tongue) -> [AVSpeechSynthesisVoice] {
        let all = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == language.rawValue && !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice) }
        return Dictionary(grouping: all, by: name).values.compactMap { $0.max { $0.quality.rawValue < $1.quality.rawValue } }
            .sorted { $0.quality == $1.quality ? name($0) < name($1) : $0.quality.rawValue > $1.quality.rawValue }
    }

    /// 자동(영어): 내려받은 남성 음성, macOS에 들어 있는 남성 음성, 나머지 차례. 들어 보고 기호를 맞게 읽는 것을 확인한 순서이다.
    static func automatic(_ all: [AVSpeechSynthesisVoice], _ language: Tongue) -> AVSpeechSynthesisVoice? {
        if language != .en { return all.first { $0.quality != .default } ?? all.first { !$0.identifier.contains("eloquence") } ?? all.first }
        return all.first { $0.quality != .default && name($0) == "Nathan" } ?? all.first { $0.quality != .default && $0.gender == .male }
            ?? ["Reed", "Eddy", "Rocko", "Samantha"].lazy.compactMap { n in all.first { name($0) == n } }.first ?? all.first
    }

    /// 시스템 음성. 한국어 음성(유나)으로는 영어를 제대로 읽지 못하므로 읽을 언어와 같을 때만 쓴다. voice가 nil이면 앱이 고를 수 없는 음성(Siri)이다.
    static func system(_ tongue: Tongue) -> (label: String, voice: AVSpeechSynthesisVoice?)? {
        let id = NSSpeechSynthesizer.defaultVoice, voice = AVSpeechSynthesisVoice(identifier: id.rawValue), about = NSSpeechSynthesizer.attributes(forVoice: id)
        let language = voice?.language ?? about[.localeIdentifier] as? String ?? ""
        return language.hasPrefix(tongue.rawValue.prefix(2)) ? (voice?.name ?? about[.name] as? String ?? "Siri", voice) : nil
    }

    static func now(_ language: Tongue) -> Voices {
        let all = installed(language)
        return Voices(all: all.map { Voice(name: name($0), label: $0.name) }, auto: automatic(all, language)?.name ?? "", system: system(language)?.label ?? "")
    }
}

/// `--speak`로 실행된 쪽. 표준 입력으로 한 줄에 하나씩 받아 읽고, 새로 받으면 읽던 것을 그친다.
@MainActor final class SpeechHelper: NSObject, @preconcurrency AVSpeechSynthesizerDelegate {
    nonisolated static let argument = "--speak", listArgument = "--list-voices"
    private static let idle = 60.0   // 이만큼(초) 쓰지 않으면 끝낸다.
    private let synthesizer = AVSpeechSynthesizer()
    private var finished: CheckedContinuation<Void, Never>?
    private var work: Task<Void, Never>?, waiting = 0, isClosed = false
    private var player: AVAudioPlayer?, waker: AVAudioPlayer?, lastSound = -Double.infinity

    nonisolated static func printVoices() { if let data = try? JSONEncoder().encode(Voices.now(CommandLine.arguments.lazy.compactMap(Tongue.init).first ?? .en)) { FileHandle.standardOutput.write(data) } }

    static func serve() {
        let helper = SpeechHelper()
        helper.synthesizer.delegate = helper
        Thread.detachNewThread {
            while let line = readLine() {
                guard let request = try? JSONDecoder().decode(SpeechRequest.self, from: Data(line.utf8)) else { continue }
                DispatchQueue.main.async { helper.take(request) }
            }
            DispatchQueue.main.async { helper.isClosed = true; helper.rest() }   // 앱이 끝났다.
        }
        helper.rest()
        withExtendedLifetime(helper) { RunLoop.main.run() }
    }

    private func take(_ request: SpeechRequest) {
        let before = work
        before?.cancel()
        waiting += 1
        work = Task {
            await before?.value
            if !Task.isCancelled { await speak(request) }
            waiting -= 1
            rest()
        }
    }

    /// 할 일이 없으면 끝낼 때를 정한다.
    private func rest() {
        guard waiting == 0 else { return }
        if isClosed { exit(0) }
        let now = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.idle) { [self] in if waiting == 0, work == now { exit(0) } }
    }

    private func speak(_ request: SpeechRequest) async {
        let all = Voices.installed(request.language), system = request.voice == "system" ? Voices.system(request.language) : nil
        let voice = system.map(\.voice) ?? all.first { Voices.name($0) == request.voice } ?? Voices.automatic(all, request.language)
        if voice == nil, system == nil { exit(1) }
        // 음성을 준비하는 동안 스피커를 깨워 기다리는 시간을 줄인다.
        let start = ProcessInfo.processInfo.systemUptime, wakes = request.wakes && start - lastSound > 5
        if wakes, request.file == nil { wake() }
        defer { waker?.stop(); waker = nil }
        var sound: [Float] = [], rate = 0.0
        for item in request.items {
            let (part, r) = await render(item, voice)
            if Task.isCancelled { return }
            guard !part.isEmpty else { continue }
            if !sound.isEmpty { sound += [Float](repeating: 0, count: Int(r * 0.5)) }
            sound += Sound.soften(Sound.trim(part), rate: r)
            rate = r
        }
        guard !sound.isEmpty else { return }
        let wav = Sound.wav(sound + [Float](repeating: 0, count: Int(rate * 0.1)), rate: rate)
        if let file = request.file { try? wav.write(to: URL(fileURLWithPath: file)); return }
        guard let player = try? AVAudioPlayer(data: wav) else { exit(1) }
        self.player = player
        player.prepareToPlay()
        let delay = wakes ? max(0.05, 0.8 - (ProcessInfo.processInfo.systemUptime - start)) : 0
        if delay > 0 { player.play(atTime: player.deviceCurrentTime + delay) } else { player.play() }
        try? await Task.sleep(for: .seconds(delay))
        waker?.setVolume(0, fadeDuration: 0.1)
        try? await Task.sleep(for: .seconds(player.duration + 0.05))
        player.stop()
        lastSound = ProcessInfo.processInfo.systemUptime
    }

    private func wake() {
        waker = try? AVAudioPlayer(data: Sound.wav(Sound.hiss, rate: 22050))
        waker?.numberOfLoops = -1
        waker?.play()
    }

    /// 음성이 내는 소리를 스피커로 보내지 않고 받는다.
    private func render(_ item: Spoken, _ voice: AVSpeechSynthesisVoice?) async -> ([Float], Double) {
        final class Box: @unchecked Sendable { let lock = NSLock(); var samples: [Float] = [], rate = 0.0 }
        let box = Box()
        let utterance = item.ipa.map { AVSpeechUtterance(attributedString: NSAttributedString(string: item.text, attributes: [NSAttributedString.Key(AVSpeechSynthesisIPANotationAttribute): $0])) } ?? AVSpeechUtterance(string: item.text)
        utterance.voice = voice
        let giveUp = DispatchWorkItem { [self] in synthesizer.stopSpeaking(at: .immediate); done() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: giveUp)
        await withCheckedContinuation { c in
            finished = c
            synthesizer.write(utterance) { buffer in
                guard let b = buffer as? AVAudioPCMBuffer, b.frameLength > 0 else { return }
                box.lock.withLock { box.samples += Sound.samples(b); box.rate = b.format.sampleRate }
            }
        }
        giveUp.cancel()
        return box.lock.withLock { (box.samples, box.rate) }
    }
    private func done() { finished?.resume(); finished = nil }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { done() }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) { done() }
}

/// 소리 다듬기
enum Sound {
    static func samples(_ b: AVAudioPCMBuffer) -> [Float] {
        let n = Int(b.frameLength), step = b.stride
        if let p = b.floatChannelData { return (0..<n).map { p[0][$0 * step] } }
        if let p = b.int16ChannelData { return (0..<n).map { Float(p[0][$0 * step]) / 32768 } }
        if let p = b.int32ChannelData { return (0..<n).map { Float(p[0][$0 * step]) / 2147483648 } }
        return []
    }

    /// 앞뒤의 조용한 부분을 뗀다.
    static func trim(_ x: [Float]) -> [Float] {
        guard let a = x.firstIndex(where: { abs($0) > 0.003 }), let b = x.lastIndex(where: { abs($0) > 0.003 }) else { return [] }
        return Array(x[a...b])
    }

    /// Nathan은 s와 z가 모음만큼 커서 거슬린다(words -3dB). 높은 소리가 두드러지는 곳만 가장 큰 소리보다 16dB 작게 누른다.
    static func soften(_ x: [Float], rate: Double) -> [Float] {
        let high = highPass(highPass(x, rate).reversed(), rate).reversed() as [Float], low = zip(x, high).map { $0 - $1 }
        let n = Int(rate / 100), h = level(high, n), l = level(low, n), top = (level(x, n * 2).max() ?? 0) * 0.158
        let gain = mean(zip(h, l).map { $0 > $1 * 0.7 ? min(1, top / max($0, 1e-9)) : 1 }, n)
        return x.indices.map { low[$0] + high[$0] * gain[$0] }
    }
    private static func level(_ x: [Float], _ n: Int) -> [Float] { mean(x.map { $0 * $0 }, n).map { max($0, 0).squareRoot() } }
    /// 앞뒤 n개의 평균. 끝에서는 있는 것만 평균한다.
    private static func mean(_ x: [Float], _ n: Int) -> [Float] {
        var sum = [Double](repeating: 0, count: x.count + 1)
        for i in x.indices { sum[i + 1] = sum[i] + Double(x[i]) }
        return x.indices.map { i in let a = max(i - n / 2, 0), b = min(i + n - n / 2, x.count); return Float((sum[b] - sum[a]) / Double(b - a)) }
    }
    /// 3kHz보다 높은 소리만 남긴다 (2차 버터워스).
    private static func highPass(_ x: some Sequence<Float>, _ rate: Double) -> [Float] {
        let w = 2 * Double.pi * 3000 / rate, c = cos(w), alpha = sin(w) / 2.0.squareRoot(), a0 = 1 + alpha
        let b0 = (1 + c) / 2 / a0, b1 = -(1 + c) / a0, a1 = -2 * c / a0, a2 = (1 - alpha) / a0
        var (x1, x2, y1, y2) = (0.0, 0.0, 0.0, 0.0)
        return x.map { s in
            let v = Double(s), y = b0 * v + b1 * x1 + b0 * x2 - a1 * y1 - a2 * y2
            (x2, x1, y2, y1) = (x1, v, y1, y)
            return Float(y)
        }
    }

    /// 스피커를 깨우는 작은 「쉬」 소리 2초(-45dB). 더 작으면(-60dB) 켜지지 않는 기기가 있었다.
    static var hiss: [Float] {
        var seed: UInt64 = 1, low = 0.0
        let x = (0..<44100).map { i -> Double in
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            low += 0.2 * (Double(seed >> 33) / Double(1 << 30) - 1 - low)
            return low * min(1, Double(i) / 2205)
        }
        let size = (x.reduce(0) { $0 + $1 * $1 } / Double(x.count)).squareRoot()
        return x.map { Float($0 / size * 0.0056) }
    }

    static func wav(_ x: [Float], rate: Double) -> Data {
        var d = Data()
        func put(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func put(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let size = UInt32(x.count * 2), r = UInt32(rate)
        d.append(contentsOf: Array("RIFF".utf8)); put(36 + size); d.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(r); put(r * 2); put(UInt16(2)); put(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); put(size)
        for s in x { put(UInt16(bitPattern: Int16(max(-1, min(1, s)) * 32767))) }
        return d
    }
}

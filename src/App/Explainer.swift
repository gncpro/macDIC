import Foundation
#if canImport(FoundationModels) && arch(arm64)
import FoundationModels
#endif

/// 단어 차이를 설명하는 기기 내 Apple AI. 쓸 수 없는 Mac에서는 이유만 알려 주고, 사전 비교는 그대로 쓸 수 있다.
enum Explainer {
    static var unavailableReason: String? {
        #if canImport(FoundationModels) && arch(arm64)
        guard #available(macOS 26, *) else { return loc("차이 설명은 macOS 26 이상에서 쓸 수 있습니다.") }
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available: return model.supportsLocale(Locale(identifier: Language.code)) ? nil : loc("이 Mac의 Apple AI가 이 언어를 지원하지 않습니다.")
        case .unavailable(.appleIntelligenceNotEnabled): return loc("시스템 설정에서 Apple Intelligence를 켜면 차이 설명을 볼 수 있습니다.")
        case .unavailable(.modelNotReady): return loc("Apple AI 모델을 준비하는 중입니다. 잠시 뒤 다시 시도하세요.")
        case .unavailable: return loc("이 Mac에서는 Apple AI를 쓸 수 없습니다.")
        }
        #else
        return loc("이 Mac에서는 Apple AI를 쓸 수 없습니다.")
        #endif
    }

    /// 단어마다 언제 쓰는지. 지금까지 만든 글 전체를 차례로 돌려준다.
    static func usage(_ cards: [Card]) -> AsyncThrowingStream<String, Error> {
        stream { out, examples in
            #if canImport(FoundationModels) && arch(arm64)
            guard #available(macOS 26, *) else { return }
            let ask = data(cards, examples) + "\n\nExplain how these words differ: \(names(cards))"
            func write<T: Generable>(_ type: T.Type, _ words: (T.PartiallyGenerated) -> [(word: String?, usage: String?)]) async throws {
                for try await part in LanguageModelSession(instructions: instructions).streamResponse(to: ask, generating: type, options: options) {
                    let text = words(part.content).compactMap { w in w.word.map { "\($0): \(w.usage ?? "")" } }.joined(separator: "\n")
                    if isLooping(text) { throw Looping() }
                    out(text)
                }
            }
            if Language.code == "ko" { try await write(KoreanUsages.self) { ($0.words ?? []).map { ($0.word, $0.usage) } } }
            else { try await write(Usages.self) { ($0.words ?? []).map { ($0.word, $0.usage) } } }
            #endif
        }
    }

    /// 쓰려는 문장이나 상황에 맞는 단어와 이유
    static func choose(_ cards: [Card], for sentence: String) -> AsyncThrowingStream<String, Error> {
        stream { out, examples in
            #if canImport(FoundationModels) && arch(arm64)
            guard #available(macOS 26, *) else { return }
            let ask = data(cards, examples) + "\n\nChoose from: \(names(cards))\nLearner's sentence or situation: \"\(sentence.prefix(300))\""
            func write<T: Generable>(_ type: T.Type, _ choice: (T.PartiallyGenerated) -> (best: String?, reason: String?)) async throws {
                for try await part in LanguageModelSession(instructions: instructions).streamResponse(to: ask, generating: type, options: options) {
                    let c = choice(part.content)
                    if isLooping(c.reason ?? "") { throw Looping() }
                    if let best = c.best { out("👉 \(best): \(c.reason ?? "")") }
                }
            }
            if Language.code == "ko" { try await write(KoreanChoice.self) { ($0.best, $0.reason) } } else { try await write(Choice.self) { ($0.best, $0.reason) } }
            #endif
        }
    }

    #if canImport(FoundationModels) && arch(arm64)
    @available(macOS 26, *) private static var options: GenerationOptions { GenerationOptions(sampling: .greedy, maximumResponseTokens: 600) }
    #endif

    /// 작은 모델은 가끔 같은 말을 끝없이 되풀이한다. 끝부분이 몇 낱말만으로 채워지면 멈춘다.
    struct Looping: Error {}
    static func isLooping(_ text: String) -> Bool {
        let tail = text.split { $0.isWhitespace || $0.isPunctuation }.suffix(30)
        return tail.count == 30 && Set(tail).count <= 12
    }

    private static func stream(_ body: @escaping @Sendable (@escaping (String) -> Void, _ examples: Bool) async throws -> Void) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { out in
            let task = Task {
                do {
                    // 사전 예문에 민감한 표현이 섞이면 모델이 답을 거부하므로, 한 번은 예문을 빼고 다시 묻는다.
                    do { try await body({ out.yield($0) }, true) } catch where !Task.isCancelled { try await body({ out.yield($0) }, false) }
                    out.finish()
                } catch { out.finish(throwing: error) }
            }
            out.onTermination = { _ in task.cancel() }
        }
    }

    private static var instructions: String {
        let korean = Language.code == "ko"
        return """
        You are a bilingual dictionary editor helping a \(korean ? "Korean " : "")learner choose between similar English words. The person's locale is \(korean ? "ko_KR" : "en_US"). \
        You MUST respond in \(korean ? "Korean, but keep the English words themselves in English" : "English"). Base every statement on the dictionary data.
        """
    }
    private static func names(_ cards: [Card]) -> String { cards.map(\.title).joined(separator: ", ") }
    private static func data(_ cards: [Card], _ examples: Bool) -> String {
        func isSensitive(_ t: String) -> Bool { t.range(of: "sex|성적|성교", options: [.regularExpression, .caseInsensitive]) != nil }
        var blocks: [String] = []
        for c in cards {
            var lines = ["### \(c.title)"]
            for section in c.sections.filter({ !$0.isThesaurus }).prefix(2).reversed() {
                for sense in section.senses.prefix(4) where examples || !isSensitive(sense.meaning) {
                    var line = "- " + String(plain(sense.meaning).prefix(150))
                    if examples, !sense.example.isEmpty { line += " | 예: " + String(sense.example.prefix(80)) }
                    lines.append(line)
                }
            }
            blocks.append(lines.joined(separator: "\n"))
        }
        return blocks.joined(separator: "\n\n")
    }
}

#if canImport(FoundationModels) && arch(arm64)
// 답할 언어로 쓴 안내가 있어야 설명이 안정적이라 언어별로 따로 둔다.
@available(macOS 26, *) @Generable struct KoreanUsages {
    @Generable struct Word {
        @Guide(description: "The English word being explained, copied exactly") var word: String
        @Guide(description: "한국어 한 문장. 이 단어를 언제, 무엇에 쓰는지. 다른 단어와 구별되는 점을 구체적으로") var usage: String
    }
    @Guide(description: "각 단어마다 하나씩") var words: [Word]
}

@available(macOS 26, *) @Generable struct KoreanChoice {
    @Guide(description: "The best English word for the learner's sentence, copied exactly from the list") var best: String
    @Guide(description: "한국어 한두 문장. 왜 그 단어가 맞고 다른 단어는 맞지 않는지") var reason: String
}

@available(macOS 26, *) @Generable struct Usages {
    @Generable struct Word {
        @Guide(description: "The English word being explained, copied exactly") var word: String
        @Guide(description: "One sentence in English: when and for what this word is used, and specifically what sets it apart from the other words") var usage: String
    }
    @Guide(description: "One item for each word") var words: [Word]
}

@available(macOS 26, *) @Generable struct Choice {
    @Guide(description: "The best English word for the learner's sentence, copied exactly from the list") var best: String
    @Guide(description: "One or two sentences in English: why that word fits and the others do not") var reason: String
}
#endif

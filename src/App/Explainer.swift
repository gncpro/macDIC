import Foundation
#if canImport(FoundationModels) && arch(arm64)
import FoundationModels
#endif

/// 단어 차이를 설명하는 기기 내 Apple AI. 쓸 수 없는 Mac에서는 이유만 알려 주고, 사전 비교는 그대로 쓸 수 있다.
enum Explainer {
    /// AI를 쓸 수 없는 까닭
    enum Blocked: CaseIterable {
        case oldSystem, off, notReady, language, unsupported
        var text: String {
            switch self {
            case .oldSystem: loc("차이 설명은 macOS 26 이상에서 쓸 수 있습니다.")
            case .off:   // macOS 27부터는 설정 이름이 「Siri」이다.
                if #available(macOS 27, *) { loc("시스템 설정의 「Siri」에서 Apple Intelligence를 켜면 차이 설명을 볼 수 있습니다.") }
                else { loc("시스템 설정의 「Apple Intelligence 및 Siri」에서 Apple Intelligence를 켜면 차이 설명을 볼 수 있습니다.") }
            case .notReady: loc("Apple AI 모델을 준비하는 중입니다. 준비가 끝나면 설명이 자동으로 나옵니다.")
            case .language: loc("이 Mac의 Apple AI가 이 언어를 지원하지 않습니다.")
            case .unsupported: loc("이 Mac에서는 Apple AI를 쓸 수 없습니다.")
            }
        }
    }

    static var blocked: Blocked? {
        #if canImport(FoundationModels) && arch(arm64)
        guard #available(macOS 26, *) else { return .oldSystem }
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available: return model.supportsLocale(Locale(identifier: Language.code)) ? nil : .language
        case .unavailable(.appleIntelligenceNotEnabled): return .off
        case .unavailable(.modelNotReady): return .notReady
        case .unavailable: return .unsupported
        }
        #else
        return .unsupported
        #endif
    }

    /// 단어마다 언제 쓰는지. 지금까지 만든 글 전체를 차례로 돌려준다.
    static func usage(_ cards: [Card]) -> AsyncThrowingStream<String, Error> {
        stream { out, examples in
            #if canImport(FoundationModels) && arch(arm64)
            guard #available(macOS 26, *) else { return }
            let ask = data(cards, examples) + "\n\nExplain how these words differ: \(names(cards))"
            if !isEnglish(cards) {
                let labels = labels(cards)
                let schema = try object("Usages", labels.map { ($0, .init(type: String.self)) })
                for try await part in LanguageModelSession(instructions: mixedInstructions).streamResponse(to: ask, schema: schema, options: options) {
                    let text = labels.compactMap { l in (try? part.content.value(String.self, forProperty: l)).map { "\(l): \($0)" } }.joined(separator: "\n")
                    if isLooping(text) { throw Looping() }
                    out(text)
                }
                return
            }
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
            if !isEnglish(cards) {
                let schema = try object("Choice", [("best", .init(name: "Best", anyOf: labels(cards))), ("reason", .init(type: String.self))])
                for try await part in LanguageModelSession(instructions: mixedInstructions).streamResponse(to: ask, schema: schema, options: options) {
                    let reason = (try? part.content.value(String.self, forProperty: "reason")) ?? ""
                    if isLooping(reason) { throw Looping() }
                    if let best = try? part.content.value(String.self, forProperty: "best"), labels(cards).contains(best) { out("👉 \(best): \(reason)") }
                }
                return
            }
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

    /// 우리말에 맞는 영어 표현. 맞는지는 부르는 쪽에서 사전으로 확인한다.
    /// 안전 필터가 멀쩡한 국어사전 풀이를 거부하기도 하므로(완성도), 예문이 있으면 예문을, 없으면 풀이를 주고, 그래도 거부하면 단어만으로 다시 묻는다.
    static func suggest(_ query: String, meaning: String, example: String) async throws -> [String] {
        #if canImport(FoundationModels) && arch(arm64)
        guard #available(macOS 26, *) else { return [] }
        let hint = !example.isEmpty ? "\nUsed as in: \(example.prefix(100))" : !meaning.isEmpty ? "\nKorean dictionary: \(meaning.prefix(150))" : ""
        let asks = hint.isEmpty ? [""] : [hint, ""]
        for (i, a) in asks.enumerated() {
            do { return try await LanguageModelSession(instructions: suggesting).respond(to: "Korean: \(query)" + a, generating: Equivalents.self, options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 160)).content.words } catch {
                try Task.checkCancellation()
                if i == asks.count - 1 { throw error }
            }
        }
        #endif
        return []
    }
    private static let suggesting = """
        You are a professional Korean-English translator. A Korean learner of English cannot recall the English for a Korean expression. \
        Give the English that native speakers would actually use for it. Never repeat a word. The person's locale is ko_KR.
        """

    #if canImport(FoundationModels) && arch(arm64)
    @available(macOS 26, *) private static var options: GenerationOptions { GenerationOptions(sampling: .greedy, maximumResponseTokens: 600) }
    /// 비교 중인 단어만 답할 수 있게 실행할 때 만드는 답의 틀
    @available(macOS 26, *) private static func object(_ name: String, _ parts: [(String, DynamicGenerationSchema)]) throws -> GenerationSchema {
        try GenerationSchema(root: DynamicGenerationSchema(name: name, properties: parts.map { .init(name: $0.0, schema: $0.1) }), dependencies: [])
    }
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
    /// 영어가 아닌 말이 섞인 비교. 영어 단어용 안내를 그대로 주면 입력한 단어 대신 영어 뜻을 설명한다.
    private static var mixedInstructions: String {
        let korean = Language.code == "ko"
        return """
        You are a multilingual dictionary editor helping a \(korean ? "Korean " : "")learner understand how similar words differ. The words may come from different languages. \
        The person's locale is \(korean ? "ko_KR" : "en_US"). You MUST respond in \(korean ? "Korean" : "English"). Explain the listed words themselves, not their English translations. \
        For each word, say in one or two sentences when it is used and what sets it apart from the others. Base every statement on the dictionary data.
        """
    }
    static func isEnglish(_ cards: [Card]) -> Bool { cards.allSatisfy { $0.language == nil && $0.title.range(of: #"[^\p{Latin}\P{L}]"#, options: .regularExpression) == nil } }
    /// 답에 쓸 단어 이름. 다른 말로 찾은 두 단어의 표제어가 같으면 입력한 말로 구별한다.
    private static func labels(_ cards: [Card]) -> [String] { Set(cards.map(\.title)).count == cards.count ? cards.map(\.title) : cards.map(\.word) }
    private static func names(_ cards: [Card]) -> String { (isEnglish(cards) ? cards.map(\.title) : labels(cards)).joined(separator: ", ") }
    private static func data(_ cards: [Card], _ examples: Bool) -> String {
        func isSensitive(_ t: String) -> Bool { t.range(of: "sex|성적|성교", options: [.regularExpression, .caseInsensitive]) != nil }
        var blocks: [String] = []
        for (c, name) in zip(cards, isEnglish(cards) ? cards.map(\.title) : labels(cards)) {
            var lines = ["### \(name)" + (c.language == .fr ? " (French word)" : "")]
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
@available(macOS 26, *) @Generable struct Equivalents {
    @Guide(description: "Different natural English equivalents, the most common first", .minimumCount(5), .maximumCount(7)) var words: [String]
}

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

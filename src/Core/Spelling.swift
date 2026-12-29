import AppKit

/// 결과가 없을 때 쓰는 macOS 철자 검사. 메인 스레드에서 쓴다.
struct Spelling {
    let guesses: [String], misspelled: Bool
    init(_ query: String) {
        let checker = NSSpellChecker.shared
        guesses = checker.guesses(forWordRange: NSRange(location: 0, length: query.utf16.count), in: query, language: "en", inSpellDocumentWithTag: 0) ?? []
        misspelled = checker.checkSpelling(of: query, startingAt: 0, language: "en", wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).length > 0
    }
}

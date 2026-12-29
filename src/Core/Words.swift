import Foundation

/// 유의어 사전의 줄임 표기를 푼다: "fade/melt away" → "fade away", "melt away"
func alternatives(_ s: String) -> [String] {
    s.split(separator: " ").reduce([""]) { made, word in
        made.flatMap { head in word.split(separator: "/").map { head.isEmpty ? String($0) : head + " " + $0 } }
    }
}

/// "humble, modest", "humble / modest", "humble vs modest" → 비교할 단어들
func wordsToCompare(_ s: String) -> [String] {
    var seen = Set<String>()
    let words = s.replacingOccurrences(of: #"\s+vs\.?\s+"#, with: ",", options: [.regularExpression, .caseInsensitive])
        .split { ",/\n".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    return Array(words.prefix(4))
}

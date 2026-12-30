import Foundation

/// 업데이트 창과 「macDIC 정보」에 보일 바뀐 점. `CHANGELOG.md`는 버전마다 영어와 한국어를 함께 적으므로, 쓰는 언어로 된 내용만 고른다.
enum ReleaseNotes {
    /// 언어마다 그 언어로 쓴 이름이 제목이다: English, 한국어
    private static func heading(_ code: String) -> String { Locale(identifier: code).localizedString(forLanguageCode: code) ?? code }
    private static let headings = Set(["en", "ko"].map(heading))

    /// 앱에 들어 있는 바뀐 점. 최신 버전부터 버전과 내용(마크다운)을 짝지어 돌려준다. 기록이 쌓여도 길어지지 않게 최근 것만 준다.
    static func versions(in markdown: String = file, language: String) -> [(version: String, items: [String])] {
        var out: [(version: String, items: [String])] = [], isMine = false
        for line in markdown.split(separator: "\n") {
            if line.hasPrefix("## ") { out.append((String(line.dropFirst(3)), [])); isMine = false }
            else if line.hasPrefix("### ") { isMine = line.dropFirst(4) == heading(language) }
            else if line.hasPrefix("- "), isMine, !out.isEmpty { out[out.count - 1].items.append(String(line.dropFirst(2))) }
        }
        return Array(out.filter { !$0.items.isEmpty }.prefix(3))
    }
    static let file = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""

    /// 업데이트 창에는 설치된 버전보다 새로운 내용만 남긴다. 고를 것이 없으면 nil을 돌려주어 원래 글을 그대로 보이게 한다.
    static func trimmed(_ all: NSAttributedString, after installed: String, language: String) -> NSAttributedString? {
        let out = NSMutableAttributedString(), text = all.string as NSString
        var isNew = false, isMine = false, hasText = false
        text.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: .byParagraphs) { line, _, range, _ in
            let line = (line ?? "").trimmingCharacters(in: .whitespaces)
            if line.range(of: #"^\d+(\.\d+)+$"#, options: .regularExpression) != nil {
                isNew = line.compare(installed, options: .numeric) == .orderedDescending
                isMine = true
            } else if headings.contains(line) {
                isMine = line == heading(language)
                return
            } else if isNew, isMine, !line.isEmpty { hasText = true }
            if isNew, isMine { out.append(all.attributedSubstring(from: range)) }
        }
        return hasText ? out : nil
    }
}

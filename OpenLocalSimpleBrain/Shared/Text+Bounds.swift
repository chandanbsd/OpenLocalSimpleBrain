import Foundation

extension StringProtocol {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }

    /// The longest prefix of whole characters that takes at most `limit` bytes inside a JSON string.
    /// The result is a verbatim part of the text, and its plain UTF-8 form is never longer than `limit`.
    func prefix(jsonBytes limit: Int) -> String {
        var size = 0
        var end = startIndex
        while end != endIndex {
            size += self[end].unicodeScalars.reduce(0) { $0 + $1.jsonByteCount }
            if size > limit { break }
            formIndex(after: &end)
        }
        return String(self[..<end])
    }
}

private extension Unicode.Scalar {
    var jsonByteCount: Int {
        switch value {
        case 0...31: 6
        case 34, 47, 92: 2
        default: utf8.count
        }
    }
}

extension Int {
    /// “1 note” or “12 notes”.
    var noteCount: String { self == 1 ? "1 note" : "\(formatted()) notes" }
}

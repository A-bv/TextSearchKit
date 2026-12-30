import UIKit

/// Builds what VoiceOver reads for a match: a position you pass in, then the whole word
/// the match touches, then a short piece of the sentence around it, so the user hears
/// which word is current and where it sits. Pure text work on a text and a range, with
/// no reference to the search bar.
enum SpokenResults {
    /// `position`, then the matched word, then a little of the sentence around it.
    /// Returns just `position` when the word stands alone or the range falls outside
    /// `text`. When `language` is set (the text view's `accessibilityLanguage`), the
    /// word and the surrounding text are tagged with it so they are not read in the
    /// bar's own voice; the position keeps the bar's voice.
    static func announcement(
        position: String,
        matchRange: NSRange,
        in text: NSString,
        language: String?
    ) -> NSAttributedString {
        let result = NSMutableAttributedString(string: position)
        guard matchRange.location != NSNotFound, NSMaxRange(matchRange) <= text.length else {
            return result
        }
        let word = text.substring(with: wordRange(containing: matchRange, in: text))
        let snippet = contextSnippet(for: matchRange, in: text)

        func appendContent(_ string: String) {
            result.append(NSAttributedString(string: ". "))
            let start = result.length
            result.append(NSAttributedString(string: string))
            if let language {
                result.addAttribute(
                    .accessibilitySpeechLanguage,
                    value: language,
                    range: NSRange(location: start, length: (string as NSString).length)
                )
            }
        }
        appendContent(word)
        if let snippet { appendContent(snippet) }
        return result
    }

    /// The range that covers every whole word the match touches, from the first word's
    /// start to the last word's end, so a multi-word match like "cat sat" is spoken in
    /// full. Searched within the match's own paragraph. If no word sits there (for
    /// example the match is punctuation or an emoji), `range` is returned so the matched
    /// text itself is still spoken.
    static func wordRange(containing range: NSRange, in text: NSString) -> NSRange {
        let bounds = text.lineRange(for: range)
        var first: NSRange?
        var last: NSRange?
        text.enumerateSubstrings(in: bounds, options: .byWords) { _, wordRange, _, stop in
            if NSIntersectionRange(wordRange, range).length > 0 {
                if first == nil { first = wordRange }
                last = wordRange
            } else if first != nil {
                stop.pointee = true // words come in order, so the match is now behind us
            }
        }
        guard let first, let last else { return range }
        return NSRange(location: first.location, length: NSMaxRange(last) - first.location)
    }

    /// A short piece of the sentence around the match: up to five words beyond each end
    /// of the word(s) the match touches, kept inside the one sentence, cut between
    /// words, with line breaks read as spaces. Returns `nil` when the matched word(s)
    /// fill the sentence, so they are not spoken twice.
    static func contextSnippet(for matchRange: NSRange, in text: NSString) -> String? {
        let paragraph = text.lineRange(for: matchRange)
        var sentence = paragraph
        text.enumerateSubstrings(in: paragraph, options: .bySentences) { _, sentenceRange, _, stop in
            if NSIntersectionRange(sentenceRange, matchRange).length > 0
                || NSLocationInRange(matchRange.location, sentenceRange) {
                sentence = sentenceRange
                stop.pointee = true
            }
        }
        var words: [NSRange] = []
        text.enumerateSubstrings(in: sentence, options: .byWords) { _, wordRange, _, _ in
            words.append(wordRange)
        }
        let touched = words.indices.filter { NSIntersectionRange(words[$0], matchRange).length > 0 }
        guard let firstWord = touched.first, let lastWord = touched.last else { return nil }
        // The match already fills the sentence, so there is nothing to add around it.
        guard firstWord > 0 || lastWord < words.count - 1 else { return nil }

        let low = max(0, firstWord - 5)
        let high = min(words.count - 1, lastWord + 5)
        // Reach to the sentence edge when nothing is clipped on that side, so a full
        // sentence keeps its own end punctuation; otherwise stop at the word.
        let start = low == 0 ? sentence.location : words[low].location
        let end = high == words.count - 1 ? NSMaxRange(sentence) : NSMaxRange(words[high])
        let raw = text.substring(with: NSRange(location: start, length: end - start))
        let flattened = raw
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
        return flattened.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

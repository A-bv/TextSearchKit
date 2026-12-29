import UIKit

/// A single match occurrence within a `UITextView`.
public struct MatchResult: Equatable {
    /// The matched text's range in the text view's string.
    public let range: NSRange
    public init(range: NSRange) {
        self.range = range
    }
}

private extension NSAttributedString.Key {
    /// Marks a range we highlighted. Its value is a `SearchHighlightBackup` of the
    /// original styling, so it can be restored exactly when the highlight clears.
    static let searchHighlight = NSAttributedString.Key("TextSearchKit.searchHighlight")
}

/// Boxes a range's original attributes. A reference type so two adjacent matches
/// never compare equal: equal attribute values would coalesce into one run and
/// lose the boundary between the matches. Codable so highlighted text can still be
/// archived.
@objc(TSKSearchHighlightBackup)
private final class SearchHighlightBackup: NSObject, NSSecureCoding {
    static var supportsSecureCoding: Bool { true }
    let attributes: NSAttributedString
    init(_ attributes: NSAttributedString) { self.attributes = attributes }
    func encode(with coder: NSCoder) { coder.encode(attributes, forKey: "attributes") }
    init?(coder: NSCoder) {
        guard let attributes = coder.decodeObject(of: NSAttributedString.self, forKey: "attributes") else { return nil }
        self.attributes = attributes
    }
}

private enum Constants {
    static let inactiveAlpha: CGFloat = 0.6
}

@MainActor
public extension UITextView {

    /// Highlights every case-insensitive occurrence of `query`, drawing `activeRange`
    /// at full strength and the rest dimmed.
    ///
    /// The text view's existing attributes (fonts, colors, links, attachments) are
    /// preserved: only matched ranges are touched, and clearing the highlight (an
    /// empty `query`) restores their original styling, as long as the text was not
    /// edited while highlighted.
    ///
    /// Highlights are applied directly to the text view's `textStorage`. Clear them
    /// with an empty `query` before changing the text; the engine does not track
    /// edits made while matches are showing, and characters inserted inside a match
    /// lose their styling when the highlight clears. `TextSearchBar` blocks the
    /// user's typing during a search, but a change made in code is not blocked.
    ///
    /// - Returns: the range of every match, in document order.
    @discardableResult
    func highlight(query: String, color: UIColor = .systemBlue, activeRange: NSRange? = nil) -> [NSRange] {
        let storage = textStorage
        clearSearchHighlights(in: storage)

        guard !query.isEmpty else { return [] }

        let ranges = UITextView.matchRanges(of: query, in: storage.string)
        guard !ranges.isEmpty else { return [] }

        storage.beginEditing()
        for range in ranges {
            // Back up the original styling before overwriting it, boxed so adjacent
            // matches keep separate attribute runs.
            let backup = SearchHighlightBackup(storage.attributedSubstring(from: range))
            storage.addAttribute(.searchHighlight, value: backup, range: range)

            let isActive = activeRange.map { NSEqualRanges($0, range) } ?? false
            styleMatch(range, isActive: isActive, color: color, in: storage)
        }
        storage.endEditing()
        return ranges
    }

    /// Every case-insensitive match of `word`, using the same engine as `highlight`
    /// so counts and highlights never disagree.
    func matchPositions(for word: String) -> [MatchResult] {
        UITextView.matchRanges(of: word, in: text ?? "").map(MatchResult.init)
    }

    /// Scrolls the first case-insensitive match of `word` into view. Does nothing
    /// when there is no match.
    func scrollToFirstMatch(of word: String) {
        if let first = matchPositions(for: word).first {
            scrollRangeToVisible(first.range)
        }
    }
}

// MARK: - Internal helpers

@MainActor
extension UITextView {

    /// Moves the current-match emphasis from `previous` to `activeRange`, restyling
    /// only those two ranges rather than every match, so a next/previous step stays
    /// cheap in a long document. `previous` is nil for the first match of a fresh
    /// search, when every match was just drawn inactive and only the new one needs
    /// emphasizing.
    func updateActiveMatch(from previous: NSRange?, to activeRange: NSRange, color: UIColor) {
        let storage = textStorage
        let length = storage.length
        storage.beginEditing()
        if let previous, NSMaxRange(previous) <= length {
            styleMatch(previous, isActive: false, color: color, in: storage)
        }
        if NSMaxRange(activeRange) <= length {
            styleMatch(activeRange, isActive: true, color: color, in: storage)
        }
        storage.endEditing()
    }

    /// Styles one match range as current or not: its background at the right opacity,
    /// a readable text color, and (on the current match only) a thick underline, a
    /// non-color cue so the current match is told apart without relying on shade alone.
    fileprivate func styleMatch(_ range: NSRange, isActive: Bool, color: UIColor, in storage: NSTextStorage) {
        storage.addAttribute(.backgroundColor, value: color.withAlphaComponent(isActive ? 1 : Constants.inactiveAlpha), range: range)
        storage.addAttribute(.foregroundColor, value: highlightForeground(for: color, isActive: isActive), range: range)
        if isActive {
            storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.thick.rawValue, range: range)
        } else {
            storage.removeAttribute(.underlineStyle, range: range)
        }
    }

    /// The text color (black or white) with the higher WCAG contrast against the
    /// color a match actually shows: the accent at its active or inactive opacity,
    /// composited over the text view's background. A translucent or clear background
    /// (or none) is assumed to sit over the system background, since the real backdrop
    /// behind the view is unknown. The color is dynamic, so it recomputes when the
    /// light or dark appearance changes and the contrast keeps holding in both.
    fileprivate func highlightForeground(for accent: UIColor, isActive: Bool) -> UIColor {
        let alpha = isActive ? 1 : Constants.inactiveAlpha
        return UIColor { [weak self] traits in
            let base = (self?.backgroundColor ?? .systemBackground).resolvedColor(with: traits)
            let tint = accent.resolvedColor(with: traits)
            var tr: CGFloat = 0, tg: CGFloat = 0, tb: CGFloat = 0, ta: CGFloat = 0
            var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
            guard tint.getRed(&tr, green: &tg, blue: &tb, alpha: &ta),
                  base.getRed(&br, green: &bg, blue: &bb, alpha: &ba) else { return .white }
            // A translucent or clear background shows over whatever is behind the view.
            // That backdrop is unknown, so flatten the base onto the system background to
            // keep the contrast calculation well defined instead of reading it as opaque.
            if ba < 1 {
                var sr: CGFloat = 0, sg: CGFloat = 0, sb: CGFloat = 0, sa: CGFloat = 0
                UIColor.systemBackground.resolvedColor(with: traits)
                    .getRed(&sr, green: &sg, blue: &sb, alpha: &sa)
                br = ba * br + (1 - ba) * sr
                bg = ba * bg + (1 - ba) * sg
                bb = ba * bb + (1 - ba) * sb
            }
            func mix(_ x: CGFloat, _ y: CGFloat) -> CGFloat { alpha * x + (1 - alpha) * y }
            let shown = UIColor(red: mix(tr, br), green: mix(tg, bg), blue: mix(tb, bb), alpha: 1)
            return shown.readableForegroundColor
        }
    }

    /// Restores every range we previously highlighted back to its original styling.
    private func clearSearchHighlights(in storage: NSTextStorage) {
        let full = NSRange(location: 0, length: storage.length)
        var restorations: [(range: NSRange, backup: NSAttributedString)] = []
        storage.enumerateAttribute(.searchHighlight, in: full, options: []) { value, range, _ in
            if let box = value as? SearchHighlightBackup {
                restorations.append((range, box.attributes))
            }
        }
        guard !restorations.isEmpty else { return }

        storage.beginEditing()
        // Restore the saved attributes in place; characters are never touched, so
        // two matches that touch can't shift or lose text. The run may have been
        // edited while highlighted, so it can be shorter or longer than its backup:
        // restore only where the backup still overlaps the run, and strip our
        // attributes from the rest. `range` comes from this storage, so it is in
        // bounds, and `covered` never exceeds it.
        for (range, backup) in restorations {
            let covered = min(range.length, backup.length)
            if covered > 0 {
                backup.enumerateAttributes(
                    in: NSRange(location: 0, length: covered),
                    options: []
                ) { attributes, subRange, _ in
                    let target = NSRange(location: range.location + subRange.location, length: subRange.length)
                    storage.setAttributes(attributes, range: target)
                }
            }
            if range.length > covered {
                let tail = NSRange(location: range.location + covered, length: range.length - covered)
                storage.removeAttribute(.searchHighlight, range: tail)
                storage.removeAttribute(.backgroundColor, range: tail)
                storage.removeAttribute(.foregroundColor, range: tail)
                storage.removeAttribute(.underlineStyle, range: tail)
            }
        }
        storage.endEditing()
    }

    // Pure string work with no UIKit access, so it stays off the main actor
    // and can run anywhere.
    nonisolated static func matchRanges(of query: String, in string: String) -> [NSRange] {
        // A whitespace-only query would otherwise highlight every space in the
        // document; treat it as "no search", same as an empty query.
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        let pattern = NSRegularExpression.escapedPattern(for: query)
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [] }
        let full = NSRange(string.startIndex..., in: string)
        return regex.matches(in: string, range: full).map(\.range)
    }

}

private extension UIColor {
    /// Black or white, whichever has the higher WCAG contrast ratio on the receiver.
    var readableForegroundColor: UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getRed(&r, green: &g, blue: &b, alpha: &a) else { return .white }
        // WCAG relative luminance: expand each sRGB channel to linear light, then weight.
        func linear(_ c: CGFloat) -> Double {
            let c = Double(c)
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        // 0.179 is the luminance where black and white give equal contrast; above it,
        // black is the more readable (higher-contrast) choice.
        return luminance > 0.179 ? .black : .white
    }
}

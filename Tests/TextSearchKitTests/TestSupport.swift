import XCTest
@testable import TextSearchKit

/// Shared base for the test suites: helpers used across the engine and bar tests.
@MainActor
class SearchKitTestCase: XCTestCase {

    // MARK: - Contrast

    func contrastRatio(_ a: UIColor, _ b: UIColor) -> CGFloat {
        func luminance(_ c: UIColor) -> CGFloat {
            var r: CGFloat = 0, g: CGFloat = 0, bl: CGFloat = 0, al: CGFloat = 0
            c.getRed(&r, green: &g, blue: &bl, alpha: &al)
            func lin(_ x: CGFloat) -> CGFloat { x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
            return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(bl)
        }
        let l1 = luminance(a), l2 = luminance(b)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    func opaqueColor(_ translucent: UIColor, over base: UIColor) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        translucent.getRed(&r, green: &g, blue: &b, alpha: &a)
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        base.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        return UIColor(red: a * r + (1 - a) * br, green: a * g + (1 - a) * bg, blue: a * b + (1 - a) * bb, alpha: 1)
    }

    // MARK: - Localized strings

    // A UI string as the package resolves it in the current locale, so string
    // assertions pass whatever language the simulator runs in.
    func localized(_ key: String) -> String {
        NSLocalizedString(key, bundle: TextSearchKitResources.bundle, comment: "")
    }

    func counter(_ current: Int, _ total: Int) -> String {
        String(format: localized("search.results"), current, total)
    }

    // MARK: - Highlight inspection

    func highlightCount(in textView: UITextView) -> Int {
        var count = 0
        textView.attributedText.enumerateAttribute(
            .backgroundColor,
            in: NSRange(location: 0, length: textView.attributedText.length)
        ) { value, _, _ in if value != nil { count += 1 } }
        return count
    }

    /// Background-highlight opacity at a range: 1.0 = active match, dimmed = inactive.
    func backgroundAlpha(in textView: UITextView, at range: NSRange) -> CGFloat {
        guard let color = textView.attributedText.attribute(.backgroundColor, at: range.location, effectiveRange: nil) as? UIColor else {
            return 0
        }
        var alpha: CGFloat = 0
        color.getRed(nil, green: nil, blue: nil, alpha: &alpha)
        return alpha
    }

    // MARK: - Driving the bar

    /// Attaches a bar to a text view and drives its real search path for `query`,
    /// returning the pieces a test needs. `field` is the bar's own search bar, so
    /// its text feeds the "X of Y" counter exactly as live typing would.
    func startSearch(text: String, query: String) -> (bar: TextSearchBar, textView: UITextView, field: UISearchBar) {
        let bar = TextSearchBar()
        let textView = UITextView()
        textView.text = text
        bar.attach(to: textView)
        bar.beginSearch()
        let field = bar.arrangedSubviews[1] as! UISearchBar
        field.text = query
        bar.searchBar(field, textDidChange: query)
        return (bar, textView, field)
    }
}

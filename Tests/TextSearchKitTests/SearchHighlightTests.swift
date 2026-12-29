import XCTest
@testable import TextSearchKit

@MainActor
final class SearchHighlightTests: SearchKitTestCase {

    // MARK: - matchPositions

    func testMatchPositions_findEveryCaseInsensitiveOccurrence() {
        let textView = UITextView()
        textView.text = "#sun fun #SUN rerun"

        let matches = textView.matchPositions(for: "#sun")

        XCTAssertEqual(matches.count, 2)
        XCTAssertEqual(matches.first?.range.location, 0)
        XCTAssertEqual(matches.first?.range.length, 4)
    }

    func testMatchPositions_emptyWhenNothingMatches() {
        let textView = UITextView()
        textView.text = "#sea #beach"

        XCTAssertTrue(textView.matchPositions(for: "#sun").isEmpty)
    }

    func testMatchPositions_emptyQueryReturnsEmpty() {
        let textView = UITextView()
        textView.text = "some text"

        XCTAssertTrue(textView.matchPositions(for: "").isEmpty)
    }

    func testMatchPositions_rangesAreCorrect() {
        let textView = UITextView()
        textView.text = "abcabc"

        let matches = textView.matchPositions(for: "abc")

        XCTAssertEqual(matches.count, 2)
        XCTAssertEqual(matches[0].range, NSRange(location: 0, length: 3))
        XCTAssertEqual(matches[1].range, NSRange(location: 3, length: 3))
    }

    func testMatchPositions_usesNonOverlappingMatches() {
        let textView = UITextView()
        textView.text = "aaaa"

        let matches = textView.matchPositions(for: "aa")

        XCTAssertEqual(matches.map(\.range), [
            NSRange(location: 0, length: 2),
            NSRange(location: 2, length: 2),
        ])
    }

    // MARK: - scrollToFirstMatch

    func testScrollToFirstMatch_scrollsMatchNearTheEndIntoView() {
        // A tall document in a short viewport: the first (only) match sits far
        // below the fold, so scrolling to it must move the content offset down.
        let textView = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        textView.text = String(repeating: "filler line\n", count: 200) + "needle"
        textView.layoutIfNeeded()
        XCTAssertEqual(textView.contentOffset.y, 0, accuracy: 0.5) // starts at the top

        textView.scrollToFirstMatch(of: "needle")

        XCTAssertGreaterThan(textView.contentOffset.y, 0) // scrolled down to reveal the match
    }

    func testScrollToFirstMatch_noMatch_isASafeNoOp() {
        let textView = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        textView.text = String(repeating: "filler line\n", count: 200)
        textView.layoutIfNeeded()
        let before = textView.contentOffset

        XCTAssertNoThrow(textView.scrollToFirstMatch(of: "zzz")) // no such match
        XCTAssertEqual(textView.contentOffset, before)           // nothing moved
    }

    // MARK: - highlight

    func testHighlight_appliesBackgroundToAllMatches() {
        let textView = UITextView()
        textView.text = "#sun and #sun"

        textView.highlight(query: "#sun", color: .systemPurple)

        var highlighted = 0
        textView.attributedText.enumerateAttribute(
            .backgroundColor,
            in: NSRange(location: 0, length: textView.attributedText.length)
        ) { value, _, _ in
            if value != nil { highlighted += 1 }
        }
        XCTAssertEqual(highlighted, 2)
    }

    func testHighlight_activeRangeGetsFullOpacity() {
        let textView = UITextView()
        textView.text = "cat and cat"
        let activeRange = NSRange(location: 0, length: 3)

        textView.highlight(query: "cat", color: .systemBlue, activeRange: activeRange)

        var activeAlpha: CGFloat = 0
        var inactiveAlpha: CGFloat = 0
        textView.attributedText.enumerateAttribute(
            .backgroundColor,
            in: NSRange(location: 0, length: textView.attributedText.length)
        ) { value, range, _ in
            guard let color = value as? UIColor else { return }
            color.getWhite(nil, alpha: nil)
            var a: CGFloat = 0
            color.getRed(nil, green: nil, blue: nil, alpha: &a)
            if NSEqualRanges(range, activeRange) {
                activeAlpha = a
            } else {
                inactiveAlpha = a
            }
        }
        XCTAssertGreaterThan(activeAlpha, inactiveAlpha)
    }

    func testHighlight_activeMatchIsUnderlined_othersAreNot() {
        let textView = UITextView()
        textView.text = "cat and cat and cat"
        let ranges = textView.highlight(query: "cat", color: .systemBlue, activeRange: NSRange(location: 0, length: 3))

        XCTAssertEqual(textView.attributedText.attribute(.underlineStyle, at: ranges[0].location, effectiveRange: nil) as? Int,
                       NSUnderlineStyle.thick.rawValue)
        XCTAssertNil(textView.attributedText.attribute(.underlineStyle, at: ranges[1].location, effectiveRange: nil))
        XCTAssertNil(textView.attributedText.attribute(.underlineStyle, at: ranges[2].location, effectiveRange: nil))
    }

    func testUpdateActiveMatch_movesTheUnderlineToTheNewCurrentMatch() {
        let textView = UITextView()
        textView.text = "cat and cat and cat"
        let ranges = textView.highlight(query: "cat", color: .systemBlue, activeRange: NSRange(location: 0, length: 3))

        textView.updateActiveMatch(from: ranges[0], to: ranges[1], color: .systemBlue)

        XCTAssertNil(textView.attributedText.attribute(.underlineStyle, at: ranges[0].location, effectiveRange: nil))
        XCTAssertEqual(textView.attributedText.attribute(.underlineStyle, at: ranges[1].location, effectiveRange: nil) as? Int,
                       NSUnderlineStyle.thick.rawValue)
        // The third match was neither the old nor the new current one, so it stays
        // inactive: the step must not have emphasized it.
        XCTAssertNil(textView.attributedText.attribute(.underlineStyle, at: ranges[2].location, effectiveRange: nil))
    }

    func testHighlight_restoresAnOriginalUnderlineAfterClearing() {
        let textView = UITextView()
        let original = NSMutableAttributedString(string: "cat and dog")
        original.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: NSRange(location: 0, length: 3))
        textView.attributedText = original

        textView.highlight(query: "cat", color: .systemBlue, activeRange: NSRange(location: 0, length: 3))
        XCTAssertEqual(textView.attributedText.attribute(.underlineStyle, at: 0, effectiveRange: nil) as? Int,
                       NSUnderlineStyle.thick.rawValue)

        textView.highlight(query: "", color: .systemBlue)
        XCTAssertEqual(textView.attributedText.attribute(.underlineStyle, at: 0, effectiveRange: nil) as? Int,
                       NSUnderlineStyle.single.rawValue, "the word's own underline should return after the search clears")
    }

    func testHighlight_emptyQueryClearsFormatting() {
        let textView = UITextView()
        textView.text = "hello"
        textView.highlight(query: "hello", color: .systemBlue)

        textView.highlight(query: "", color: .systemBlue)

        var highlighted = 0
        textView.attributedText.enumerateAttribute(
            .backgroundColor,
            in: NSRange(location: 0, length: textView.attributedText.length)
        ) { value, _, _ in if value != nil { highlighted += 1 } }
        XCTAssertEqual(highlighted, 0)
    }

    func testHighlight_whitespaceOnlyQueryHighlightsNothing() {
        let textView = UITextView()
        textView.text = "a b c"

        let ranges = textView.highlight(query: "   ", color: .systemBlue)

        XCTAssertTrue(ranges.isEmpty)
        var highlighted = 0
        textView.attributedText.enumerateAttribute(
            .backgroundColor,
            in: NSRange(location: 0, length: textView.attributedText.length)
        ) { value, _, _ in if value != nil { highlighted += 1 } }
        XCTAssertEqual(highlighted, 0)
    }

    func testHighlight_regexSpecialCharsDoNotCrash() {
        let textView = UITextView()
        textView.text = "price $10.00 (sale)"

        XCTAssertNoThrow(textView.highlight(query: "$10.00 ("))
    }

    func testHighlight_returnsRangesConsistentWithMatchPositions() {
        let textView = UITextView()
        textView.text = "fox FOX Fox"

        let highlighted = textView.highlight(query: "fox")
        let counted = textView.matchPositions(for: "fox").map(\.range)

        XCTAssertEqual(highlighted, counted)
        XCTAssertEqual(highlighted.count, 3)
    }

    func testHighlight_adjacentMatches_clearKeepsText() {
        let tv = UITextView()
        tv.text = "aaaa haha"

        tv.highlight(query: "aa") // two touching matches in "aaaa"
        tv.highlight(query: "")   // clear

        XCTAssertEqual(tv.text, "aaaa haha") // touching matches must not delete text
        var highlighted = 0
        tv.attributedText.enumerateAttribute(
            .backgroundColor,
            in: NSRange(location: 0, length: tv.attributedText.length)
        ) { value, _, _ in if value != nil { highlighted += 1 } }
        XCTAssertEqual(highlighted, 0)
    }

    func testHighlight_editInsideMatch_thenClear_doesNotCrash() {
        let tv = UITextView()
        tv.text = "hello cat"
        tv.highlight(query: "cat")

        tv.textStorage.deleteCharacters(in: NSRange(location: 8, length: 1)) // delete inside the match

        XCTAssertNoThrow(tv.highlight(query: "")) // clearing a shortened run must not crash
        XCTAssertEqual(tv.text, "hello ca")
    }

    func testHighlight_highlightedTextIsArchivable() {
        let tv = UITextView()
        tv.text = "cat cat"
        tv.highlight(query: "cat")

        XCTAssertNoThrow(
            try NSKeyedArchiver.archivedData(withRootObject: tv.attributedText as Any, requiringSecureCoding: true)
        )
    }

    func testHighlight_preservesOriginalAttributesAfterClear() {
        let textView = UITextView()
        let font = UIFont.boldSystemFont(ofSize: 22)
        textView.attributedText = NSAttributedString(
            string: "keep me",
            attributes: [.font: font, .foregroundColor: UIColor.systemRed]
        )

        textView.highlight(query: "keep", color: .systemBlue)
        textView.highlight(query: "") // clear

        let attrs = textView.attributedText.attributes(at: 0, effectiveRange: nil)
        XCTAssertEqual(attrs[.font] as? UIFont, font)
        XCTAssertEqual(attrs[.foregroundColor] as? UIColor, .systemRed)
        XCTAssertNil(attrs[.backgroundColor])
    }

    func testHighlight_leavesUnrelatedAttributesIntactWhileActive() {
        let textView = UITextView()
        let font = UIFont.italicSystemFont(ofSize: 18)
        textView.attributedText = NSAttributedString(string: "abc abc", attributes: [.font: font])

        textView.highlight(query: "abc", color: .systemBlue)

        // Font survives under the highlight; only color attributes are added.
        let attrs = textView.attributedText.attributes(at: 0, effectiveRange: nil)
        XCTAssertEqual(attrs[.font] as? UIFont, font)
        XCTAssertNotNil(attrs[.backgroundColor])
    }

    func testHighlight_picksForegroundByWCAGContrast() {
        let textView = UITextView()
        textView.backgroundColor = .white            // pin the surface and appearance so the
        textView.overrideUserInterfaceStyle = .light // expected color can't flip on a dark sim
        textView.text = "abc"

        func foreground(on color: UIColor) -> UIColor? {
            textView.highlight(query: "abc", color: color, activeRange: NSRange(location: 0, length: 3))
            let fg = textView.attributedText.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor
            return fg?.resolvedColor(with: textView.traitCollection)
        }

        XCTAssertEqual(foreground(on: .systemYellow), .black) // light highlight -> dark text
        XCTAssertEqual(foreground(on: .black), .white)        // dark highlight -> light text
        // At full strength on white, white text on systemBlue is only ~4.0:1 (fails WCAG AA);
        // black is ~5.4:1 and passes, so black is chosen.
        XCTAssertEqual(foreground(on: .systemBlue), .black)
    }

    func testHighlight_foregroundMeetsAAInBothStatesLightAndDark() {
        for background in [UIColor.white, UIColor.black] {              // light and dark surfaces
            for accent in [UIColor(white: 0.35, alpha: 1), UIColor.systemIndigo] {
                let tv = UITextView()
                tv.backgroundColor = background
                tv.text = "cat cat"
                let ranges = tv.highlight(
                    query: "cat", color: accent,
                    activeRange: NSRange(location: 0, length: 3) // first active, second inactive
                )
                XCTAssertEqual(ranges.count, 2)
                for range in ranges {
                    let fg = tv.attributedText.attribute(.foregroundColor, at: range.location, effectiveRange: nil) as? UIColor
                    let bg = tv.attributedText.attribute(.backgroundColor, at: range.location, effectiveRange: nil) as? UIColor
                    let shown = opaqueColor(bg!, over: background)
                    XCTAssertGreaterThanOrEqual(
                        contrastRatio(fg!, shown), 4.5,
                        "low contrast on \(background) with \(accent)"
                    )
                }
            }
        }
    }

    func testHighlight_clearBackground_meetsAAOverSystemBackground() {
        // A clear text view: the match shows over the system surface, so contrast
        // must be judged against that, not against the clear color read as opaque.
        let tv = UITextView()
        tv.backgroundColor = .clear
        tv.text = "cat cat"
        let ranges = tv.highlight(query: "cat", color: .systemIndigo,
                                  activeRange: NSRange(location: 0, length: 3))
        let system = UIColor.systemBackground.resolvedColor(with: tv.traitCollection)
        for range in ranges {
            let fg = tv.attributedText.attribute(.foregroundColor, at: range.location, effectiveRange: nil) as? UIColor
            let bg = tv.attributedText.attribute(.backgroundColor, at: range.location, effectiveRange: nil) as? UIColor
            let shown = opaqueColor(bg!, over: system) // clear base flattens to the system surface
            XCTAssertGreaterThanOrEqual(contrastRatio(fg!, shown), 4.5, "low contrast on a clear background")
        }
    }

    func testHighlight_translucentBackground_meetsAA() {
        // A near-transparent dark background in light mode shows on a light surface.
        // The color must be chosen against that flattened surface: read as opaque
        // black it would pick light text and fail AA on the light surface. 15% black
        // sits far enough from white that the inactive match catches that regression.
        let tv = UITextView()
        tv.overrideUserInterfaceStyle = .light
        let translucent = UIColor.black.withAlphaComponent(0.15)
        tv.backgroundColor = translucent
        tv.text = "cat cat"
        let ranges = tv.highlight(query: "cat", color: UIColor(white: 0.35, alpha: 1),
                                  activeRange: NSRange(location: 0, length: 3))
        let flattened = opaqueColor(translucent, over: UIColor.systemBackground.resolvedColor(with: tv.traitCollection))
        for range in ranges {
            let fg = (tv.attributedText.attribute(.foregroundColor, at: range.location, effectiveRange: nil) as? UIColor)?
                .resolvedColor(with: tv.traitCollection)
            let bg = (tv.attributedText.attribute(.backgroundColor, at: range.location, effectiveRange: nil) as? UIColor)?
                .resolvedColor(with: tv.traitCollection)
            let shown = opaqueColor(bg!, over: flattened)
            XCTAssertGreaterThanOrEqual(contrastRatio(fg!, shown), 4.5, "low contrast on a translucent background")
        }
    }

    func testHighlight_foregroundAdaptsToAppearanceChange() {
        // The stored color is dynamic. Resolved for light and for dark it must each
        // clear AA against the match color shown in that appearance, so the contrast
        // survives a light <-> dark switch while the highlight stays on screen. An
        // inactive match over the system background makes the surface, and so the
        // chosen text color, differ between the two appearances.
        let tv = UITextView()
        tv.text = "cat"
        tv.highlight(query: "cat", color: .systemBlue)
        let fg = tv.attributedText.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor
        let bg = tv.attributedText.attribute(.backgroundColor, at: 0, effectiveRange: nil) as? UIColor

        var chosen: [UIColor] = []
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let shown = opaqueColor(bg!.resolvedColor(with: traits),
                                    over: UIColor.systemBackground.resolvedColor(with: traits))
            let resolved = fg!.resolvedColor(with: traits)
            chosen.append(resolved)
            XCTAssertGreaterThanOrEqual(contrastRatio(resolved, shown), 4.5,
                                        "low contrast in \(style == .light ? "light" : "dark")")
        }
        XCTAssertEqual(chosen, [.black, .white]) // recomputed per appearance, not frozen at highlight time
    }
}

import XCTest
@testable import TextSearchKit

@MainActor
final class SearchHighlightTests: XCTestCase {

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
        textView.text = "abc"

        func foreground(on color: UIColor) -> UIColor? {
            textView.highlight(query: "abc", color: color)
            return textView.attributedText.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor
        }

        XCTAssertEqual(foreground(on: .systemYellow), .black) // light background -> dark text
        XCTAssertEqual(foreground(on: .black), .white)        // dark background -> light text
        // On systemBlue, white text is only ~4.0:1 (fails WCAG AA); black is ~5.2:1 and passes.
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

    private func contrastRatio(_ a: UIColor, _ b: UIColor) -> CGFloat {
        func luminance(_ c: UIColor) -> CGFloat {
            var r: CGFloat = 0, g: CGFloat = 0, bl: CGFloat = 0, al: CGFloat = 0
            c.getRed(&r, green: &g, blue: &bl, alpha: &al)
            func lin(_ x: CGFloat) -> CGFloat { x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
            return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(bl)
        }
        let l1 = luminance(a), l2 = luminance(b)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    private func opaqueColor(_ translucent: UIColor, over base: UIColor) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        translucent.getRed(&r, green: &g, blue: &b, alpha: &a)
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        base.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        return UIColor(red: a * r + (1 - a) * br, green: a * g + (1 - a) * bg, blue: a * b + (1 - a) * bb, alpha: 1)
    }

    // A UI string as the package resolves it in the current locale, so string
    // assertions pass whatever language the simulator runs in.
    private func localized(_ key: String) -> String {
        NSLocalizedString(key, bundle: TextSearchKitResources.bundle, comment: "")
    }

    private func counter(_ current: Int, _ total: Int) -> String {
        String(format: localized("search.results"), current, total)
    }

    // MARK: - TextSearchBar

    func testSearchBar_collapsed_pinsButtonToTrailingEdgeWithoutACallerSpacer() {
        // Mirror the documented usage: the bar pinned full-width in a container.
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        let bar = TextSearchBar()
        bar.attach(to: UITextView())
        container.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            bar.topAnchor.constraint(equalTo: container.topAnchor),
            bar.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        container.layoutIfNeeded()

        let button = bar.arrangedSubviews.last
        let spacer = bar.arrangedSubviews.first
        XCTAssertEqual(button?.frame.maxX ?? 0, 320, accuracy: 1) // button sits at the right edge
        XCTAssertGreaterThan(spacer?.frame.width ?? 0, 0)         // the bar's own spacer fills the rest
    }

    func testSearchBar_expanded_searchFieldTakesTheFreedWidth() {
        // When expanded, the spacer must collapse so the search field, not the
        // spacer, soaks up the width. Otherwise the field lays out at zero width
        // and the typed query is invisible.
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 56))
        let bar = TextSearchBar()
        bar.attach(to: UITextView())
        container.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            bar.topAnchor.constraint(equalTo: container.topAnchor),
            bar.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])

        bar.beginSearch()
        container.layoutIfNeeded()

        let spacer = bar.arrangedSubviews[0]
        let searchField = bar.arrangedSubviews[1]
        XCTAssertTrue(spacer.isHidden)                          // spacer steps aside
        XCTAssertGreaterThan(searchField.frame.width, 100)      // field fills the freed space
    }

    func testSearchBar_rightToLeft_mirrorsControlsToLeadingEdge() {
        // In LTR the controls pin to the trailing (right) edge and the spacer fills
        // the left. Under a right-to-left layout the whole thing must mirror: the
        // toggle lands at the left edge and the spacer fills the right. UIStackView
        // does this by semantic direction as long as nothing forces LTR.
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        container.semanticContentAttribute = .forceRightToLeft
        let bar = TextSearchBar()
        bar.semanticContentAttribute = .forceRightToLeft
        bar.attach(to: UITextView())
        container.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            bar.topAnchor.constraint(equalTo: container.topAnchor),
            bar.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        container.layoutIfNeeded()

        let button = bar.arrangedSubviews.last   // toggle: sits at the trailing edge
        let spacer = bar.arrangedSubviews.first  // spacer: fills the leading slack
        XCTAssertEqual(button?.frame.minX ?? -1, 0, accuracy: 1)   // toggle mirrored to the left
        XCTAssertEqual(spacer?.frame.maxX ?? 0, 320, accuracy: 1)  // spacer fills toward the right
        XCTAssertGreaterThan(spacer?.frame.width ?? 0, 0)
    }

    func testSearchBar_search_runsQueryFromCode() {
        let bar = TextSearchBar()
        let textView = UITextView()
        textView.text = "cat cat cat"
        bar.attach(to: textView)

        func highlightCount() -> Int {
            var count = 0
            textView.attributedText.enumerateAttribute(
                .backgroundColor,
                in: NSRange(location: 0, length: textView.attributedText.length)
            ) { value, _, _ in if value != nil { count += 1 } }
            return count
        }

        bar.search("cat")

        XCTAssertEqual(bar.resultsLabel.text, counter(1, 3))
        let field = bar.arrangedSubviews[1] as? UISearchBar
        XCTAssertEqual(field?.text, "cat")   // field reflects the query
        XCTAssertEqual(highlightCount(), 3)

        bar.search("dog")                    // a follow-up query with no match
        XCTAssertFalse(bar.resultsLabel.isHidden)
        XCTAssertEqual(bar.resultsLabel.text, localized("search.noMatches"))
        XCTAssertEqual(highlightCount(), 0)
    }

    func testSearchBar_textChangedDuringSearch_reSyncsCounterWithoutCrash() {
        // Replacing the text during a search is host misuse (the docs say call
        // endSearch first), but it must not crash and the counter must re-sync to
        // the new text, including a same-length replacement that a length check
        // would miss.
        let bar = TextSearchBar()
        let tv = UITextView()
        tv.text = "a cat"
        bar.attach(to: tv)
        bar.search("cat")
        XCTAssertEqual(bar.matchCount, 1)

        tv.text = "xxxxx" // same length, different text
        XCTAssertNoThrow(bar.nextMatch())
        XCTAssertEqual(bar.matchCount, 0)        // re-ran against the new text
        XCTAssertEqual(bar.resultsLabel.text, localized("search.noMatches"))

        bar.search("x")
        XCTAssertEqual(bar.matchCount, 5)
        tv.text = "y" // different length
        XCTAssertNoThrow(bar.previousMatch())
        XCTAssertEqual(bar.matchCount, 0)
    }

    func testSearchBar_readableState_reflectsTheSearch() {
        let (bar, _, _) = startSearch(text: "cat cat cat", query: "cat")
        XCTAssertTrue(bar.isSearching)
        XCTAssertEqual(bar.matchCount, 3)
        XCTAssertEqual(bar.currentMatchNumber, 1)

        bar.nextMatch()
        XCTAssertEqual(bar.currentMatchNumber, 2)

        bar.endSearch()
        XCTAssertFalse(bar.isSearching)
        XCTAssertEqual(bar.matchCount, 0)
        XCTAssertNil(bar.currentMatchNumber)
    }

    func testSearchBar_searchKeyCommands_areFindAndStep() {
        let commands = TextSearchBar().searchKeyCommands
        XCTAssertEqual(commands.count, 3)
        XCTAssertEqual(commands[0].input, "f")
        XCTAssertEqual(commands[0].modifierFlags, .command)
        XCTAssertEqual(commands[1].input, "g")
        XCTAssertEqual(commands[1].modifierFlags, .command)
        XCTAssertEqual(commands[2].input, "g")
        XCTAssertEqual(commands[2].modifierFlags, [.command, .shift])
    }

    func testSearchBar_configuration_appliesCustomValues() {
        let config = TextSearchBar.Configuration(
            placeholder: "Find",
            accentColor: .systemIndigo,
            keyboardType: .emailAddress
        )
        let bar = TextSearchBar(configuration: config)
        let field = bar.arrangedSubviews[1] as? UISearchBar
        XCTAssertEqual(field?.placeholder, "Find")
        XCTAssertEqual(field?.keyboardType, .emailAddress)
        let toggle = bar.arrangedSubviews.last as? UIButton
        XCTAssertEqual(toggle?.tintColor, .systemIndigo)
    }

    func testSearchBar_endSearch_leavesAnotherFieldFocused() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()

        let other = UITextField()
        root.view.addSubview(other)
        let bar = TextSearchBar()
        bar.attach(to: UITextView())
        root.view.addSubview(bar)

        bar.beginSearch()                 // bar is active
        other.becomeFirstResponder()      // another field takes the keyboard
        try XCTSkipUnless(other.isFirstResponder, "first responder unavailable in this test host")

        bar.endSearch()                   // closing the bar must not steal it

        XCTAssertTrue(other.isFirstResponder)
    }

    func testSearchBar_attach_endsSearchOnThePreviousView() {
        let bar = TextSearchBar()
        let viewA = UITextView()
        viewA.text = "cat cat"
        bar.attach(to: viewA)
        bar.search("cat")
        XCTAssertFalse(viewA.isEditable)                 // locked while searching
        XCTAssertGreaterThan(highlightCount(in: viewA), 0)

        bar.attach(to: UITextView())                     // switching ends the search on A

        XCTAssertTrue(viewA.isEditable)                  // restored
        XCTAssertEqual(highlightCount(in: viewA), 0)     // and cleared
    }

    func testSearchBar_endSearch_clearsHighlightAndKeepsText() {
        let (bar, tv, _) = startSearch(text: "cat cat", query: "cat")
        XCTAssertEqual(highlightCount(in: tv), 2)

        bar.endSearch()

        XCTAssertEqual(highlightCount(in: tv), 0) // highlight removed
        XCTAssertEqual(tv.text, "cat cat")        // text intact
    }

    func testSearchBar_resultsLabel_scalesWithDynamicType() {
        XCTAssertTrue(TextSearchBar().resultsLabel.adjustsFontForContentSizeCategory)
    }

    private func highlightCount(in textView: UITextView) -> Int {
        var count = 0
        textView.attributedText.enumerateAttribute(
            .backgroundColor,
            in: NSRange(location: 0, length: textView.attributedText.length)
        ) { value, _, _ in if value != nil { count += 1 } }
        return count
    }

    func testSearchBar_resolvesLocalizedStringsFromBundle() {
        // If the resource bundle is misconfigured, NSLocalizedString returns the
        // raw key ("search.open") instead of the resolved text.
        let bar = TextSearchBar()
        let toggle = bar.arrangedSubviews.last as? UIButton
        // A misconfigured bundle makes NSLocalizedString return the raw key instead.
        XCTAssertNotEqual(toggle?.accessibilityLabel, "search.open")
        XCTAssertFalse(toggle?.accessibilityLabel?.isEmpty ?? true)
    }

    func testLocalization_frenchMatchesEnglishKeys() throws {
        let bundle = TextSearchKitResources.bundle
        func keys(_ language: String) throws -> Set<String> {
            let url = try XCTUnwrap(
                bundle.url(forResource: "Localizable", withExtension: "strings",
                           subdirectory: nil, localization: language),
                "missing \(language) strings"
            )
            let dict = try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String])
            return Set(dict.keys)
        }
        let english = try keys("en")
        XCTAssertFalse(english.isEmpty)
        XCTAssertEqual(english, try keys("fr")) // both languages define the same keys
    }

    func testSearchBar_beginSearch_disablesEditingWhileActive() {
        let bar = TextSearchBar()
        let textView = UITextView()
        textView.isEditable = true
        bar.attach(to: textView)

        bar.beginSearch()

        XCTAssertFalse(textView.isEditable) // editing is disabled during search
    }

    func testSearchBar_endSearch_restoresReadOnlyTextView() {
        let bar = TextSearchBar()
        let textView = UITextView()
        textView.isEditable = false // a read-only, search-only text view
        bar.attach(to: textView)

        bar.beginSearch()
        bar.endSearch()

        // Closing search must not silently turn editing on.
        XCTAssertFalse(textView.isEditable)
    }

    func testSearchBar_endSearch_restoresEditableTextView() {
        let bar = TextSearchBar()
        let textView = UITextView()
        textView.isEditable = true
        bar.attach(to: textView)

        bar.beginSearch()
        bar.endSearch()

        XCTAssertTrue(textView.isEditable)
    }

    func testSearchBar_beginSearch_notifiesActive() {
        let bar = TextSearchBar()
        let textView = UITextView()
        bar.attach(to: textView)
        var active: Bool?
        bar.onActiveChange = { active = $0 }

        bar.beginSearch()

        XCTAssertTrue(bar.isSearching)
        XCTAssertEqual(active, true)
    }

    func testSearchBar_beginSearchWithoutAttachedTextViewDoesNotCrash() {
        let bar = TextSearchBar()
        var active: Bool?
        bar.onActiveChange = { active = $0 }

        XCTAssertNoThrow(bar.beginSearch())
        XCTAssertEqual(active, true)
    }

    func testSearchBar_onActiveChange_falseAfterClose() {
        let bar = TextSearchBar()
        let textView = UITextView()
        bar.attach(to: textView)
        var events: [Bool] = []
        bar.onActiveChange = { events.append($0) }

        bar.beginSearch()
        bar.beginSearch() // ignored: already active, so no duplicate event
        bar.endSearch()

        XCTAssertEqual(events, [true, false])
    }

    func testSearchBar_controlsMeetMinimumTapTarget() {
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 60))
        let bar = TextSearchBar()
        bar.attach(to: UITextView())
        container.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            bar.centerYAnchor.constraint(equalTo: container.centerYAnchor),
        ])
        container.layoutIfNeeded()

        // The collapsed toggle is laid out; confirm it realizes the 44pt floor.
        let toggle = try! XCTUnwrap(bar.arrangedSubviews.last as? UIButton)
        XCTAssertGreaterThanOrEqual(toggle.frame.width, 44, "control too narrow to tap")
        XCTAssertGreaterThanOrEqual(toggle.frame.height, 44, "control too short to tap")

        // Every control carries the same 44pt minimum. The previous/next buttons
        // are hidden until expanded and the open animation distorts their frames,
        // so check the constraints rather than animated frames.
        let buttons = bar.arrangedSubviews.compactMap { $0 as? UIButton }
        XCTAssertEqual(buttons.count, 3) // previous, next, toggle
        for button in buttons {
            XCTAssertTrue(button.constraints.contains {
                $0.firstAttribute == .width && $0.relation == .greaterThanOrEqual && $0.constant >= 44
            }, "control has no 44pt minimum width")
            XCTAssertTrue(button.constraints.contains {
                $0.firstAttribute == .height && $0.relation == .greaterThanOrEqual && $0.constant >= 44
            }, "control has no 44pt minimum height")
        }
    }

    // MARK: - TextSearchBar navigation

    /// Attaches a bar to a text view and drives its real search path for `query`,
    /// returning the pieces a test needs. `field` is the bar's own search bar, so
    /// its text feeds the "X of Y" counter exactly as live typing would.
    private func startSearch(text: String, query: String) -> (bar: TextSearchBar, textView: UITextView, field: UISearchBar) {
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

    /// Background-highlight opacity at a range: 1.0 = active match, dimmed = inactive.
    private func backgroundAlpha(in textView: UITextView, at range: NSRange) -> CGFloat {
        guard let color = textView.attributedText.attribute(.backgroundColor, at: range.location, effectiveRange: nil) as? UIColor else {
            return 0
        }
        var alpha: CGFloat = 0
        color.getRed(nil, green: nil, blue: nil, alpha: &alpha)
        return alpha
    }

    func testSearchBar_nextMatch_advancesWrapsAndMovesActiveHighlight() {
        let (bar, textView, _) = startSearch(text: "cat cat cat", query: "cat")
        let ranges = textView.matchPositions(for: "cat").map(\.range)
        XCTAssertEqual(bar.resultsLabel.text, counter(1, 3))

        bar.nextMatch()
        XCTAssertEqual(bar.resultsLabel.text, counter(2, 3))
        XCTAssertEqual(backgroundAlpha(in: textView, at: ranges[1]), 1.0, accuracy: 0.01)
        XCTAssertLessThan(backgroundAlpha(in: textView, at: ranges[0]), 1.0)

        bar.nextMatch()
        XCTAssertEqual(bar.resultsLabel.text, counter(3, 3))

        bar.nextMatch() // wraps back to the first match
        XCTAssertEqual(bar.resultsLabel.text, counter(1, 3))
        XCTAssertEqual(backgroundAlpha(in: textView, at: ranges[0]), 1.0, accuracy: 0.01)
    }

    func testSearchBar_previousMatch_wrapsBackward() {
        let (bar, _, _) = startSearch(text: "cat cat cat", query: "cat")
        XCTAssertEqual(bar.resultsLabel.text, counter(1, 3))

        bar.previousMatch() // wraps to the last match
        XCTAssertEqual(bar.resultsLabel.text, counter(3, 3))
    }

    func testSearchBar_noMatches_showsNoMatchesAndDisablesNavigation() {
        let (bar, _, _) = startSearch(text: "cat cat", query: "zzz")

        XCTAssertFalse(bar.resultsLabel.isHidden)
        XCTAssertEqual(bar.resultsLabel.text, localized("search.noMatches"))
        let prev = bar.arrangedSubviews[2] as? UIButton
        let next = bar.arrangedSubviews[3] as? UIButton
        XCTAssertEqual(prev?.isEnabled, false)
        XCTAssertEqual(next?.isEnabled, false)
    }

}

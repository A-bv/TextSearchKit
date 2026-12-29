import XCTest
@testable import TextSearchKit

@MainActor
final class TextSearchBarTests: SearchKitTestCase {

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

    // MARK: - Accessibility and robustness

    func testSearchBar_placeholderHint_meetsAAContrast() throws {
        let field = try XCTUnwrap(TextSearchBar().arrangedSubviews[1] as? UISearchBar)
        let hint = try XCTUnwrap(
            field.searchTextField.attributedPlaceholder?
                .attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor
        )
        // The stock placeholder gray measured 3.2:1; the hint must clear 4.5:1 AA in both appearances.
        let light = hint.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        XCTAssertGreaterThanOrEqual(contrastRatio(light, .white), 4.5, "hint too faint in light mode")
        let darkHint = hint.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        let darkBG = UIColor.systemBackground.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        XCTAssertGreaterThanOrEqual(contrastRatio(darkHint, darkBG), 4.5, "hint too faint in dark mode")
    }

    func testSearchBar_toggleIcon_survivesAFastOpenThenClose() {
        let bar = TextSearchBar()
        bar.attach(to: UITextView())
        bar.beginSearch() // starts the morph to the close icon
        bar.endSearch()   // reverses within the 0.14s out-animation

        // Let both icon animations finish; the shown icon must settle on the search glass.
        let settled = expectation(description: "icon settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { settled.fulfill() }
        wait(for: [settled], timeout: 2)
        XCTAssertFalse(bar.isSearching)
        XCTAssertEqual(bar.toggleSymbolName, "magnifyingglass")
    }

    func testSearchBar_keyCommands_driveAConformingViewController() throws {
        let vc = KeyCommandHostViewController()
        let textView = UITextView()
        textView.text = "show show show"
        vc.bar.attach(to: textView)

        // The controller exposes the three commands and implements their actions, so
        // Cmd+F / Cmd+G / Cmd+Shift+G resolve through the responder chain.
        let commands = try XCTUnwrap(vc.keyCommands)
        XCTAssertEqual(commands.count, 3)
        for command in commands {
            XCTAssertTrue(vc.responds(to: command.action), "no action for \(command.input ?? "?")")
        }

        // And the forwarding actually drives the bar.
        vc.beginSearch()
        XCTAssertTrue(vc.bar.isSearching)
        vc.bar.search("show")
        XCTAssertEqual(vc.bar.currentMatchNumber, 1)
        vc.nextMatch()
        XCTAssertEqual(vc.bar.currentMatchNumber, 2)
        vc.previousMatch()
        XCTAssertEqual(vc.bar.currentMatchNumber, 1)
        vc.previousMatch()
        XCTAssertEqual(vc.bar.currentMatchNumber, 3) // wraps to the last match
    }

    func testSearchBar_buttons_capContentSizeToProtectTheField() throws {
        guard #available(iOS 15.0, *) else { throw XCTSkip("maximumContentSizeCategory needs iOS 15") }
        let bar = TextSearchBar()
        // prev, next and toggle are arranged subviews 2, 3 and 4; capping their growth
        // keeps the field readable at the largest text sizes.
        for index in 2...4 {
            let button = try XCTUnwrap(bar.arrangedSubviews[index] as? UIButton)
            XCTAssertEqual(button.maximumContentSizeCategory, .accessibilityMedium)
        }
    }

    // MARK: - VoiceOver announcing which words match (WCAG 1.3.1)

    func testAnnouncement_oneMatch_speaksPositionThenWordThenSentence() {
        let (bar, _, _) = startSearch(text: "The cat sat on the mat.", query: "cat")
        XCTAssertEqual(
            bar.accessibleResultsText(language: nil)?.string,
            counter(1, 1) + ". cat. The cat sat on the mat."
        )
    }

    func testAnnouncement_wordStandsAlone_doesNotRepeatTheWord() {
        // Nothing surrounds the only word, so the sentence piece is dropped.
        let (bar, _, _) = startSearch(text: "cat", query: "cat")
        XCTAssertEqual(bar.accessibleResultsText(language: nil)?.string, counter(1, 1) + ". cat")
    }

    func testAnnouncement_multiWordMatch_speaksEveryWordItTouches() {
        // "cat sat" is matched as typed, so both words are spoken, not just the first.
        let (bar, _, _) = startSearch(text: "The cat sat on the mat.", query: "cat sat")
        XCTAssertEqual(
            bar.accessibleResultsText(language: nil)?.string,
            counter(1, 1) + ". cat sat. The cat sat on the mat."
        )
    }

    func testAnnouncement_matchStartingAndEndingInsideWords_speaksTheWholeWords() {
        // "at sa" runs from inside "cat" to inside "sat"; both whole words are spoken.
        let (bar, _, _) = startSearch(text: "The cat sat on the mat.", query: "at sa")
        XCTAssertEqual(
            bar.accessibleResultsText(language: nil)?.string,
            counter(1, 1) + ". cat sat. The cat sat on the mat."
        )
    }

    func testAnnouncement_matchFillingTheSentence_isNotSpokenTwice() {
        // The match is the whole sentence, so there is no surrounding piece to add.
        let (bar, _, _) = startSearch(text: "The cat sat on the mat.", query: "The cat sat on the mat")
        XCTAssertEqual(
            bar.accessibleResultsText(language: nil)?.string,
            counter(1, 1) + ". The cat sat on the mat"
        )
    }

    func testAnnouncement_noMatches_speaksTheEmptyState() {
        let (bar, _, _) = startSearch(text: "Hello world.", query: "zzz")
        XCTAssertEqual(bar.accessibleResultsText(language: nil)?.string, localized("search.noMatches"))
        XCTAssertEqual(bar.lastAnnouncement?.string, localized("search.noMatches"))
    }

    func testAnnouncement_matchInsideAWord_speaksTheWholeWord() {
        // "at" sits inside cat, sat and mat; the current match is in "cat".
        let (bar, _, _) = startSearch(text: "The cat sat on the mat.", query: "at")
        XCTAssertEqual(
            bar.accessibleResultsText(language: nil)?.string,
            counter(1, 3) + ". cat. The cat sat on the mat."
        )
    }

    func testAnnouncement_steppingAcrossMatchesInOneSentence_movesTheWord() {
        let (bar, _, _) = startSearch(text: "The cat sat on the mat.", query: "at")
        bar.nextMatch()
        XCTAssertEqual(bar.lastAnnouncement?.string, counter(2, 3) + ". sat. The cat sat on the mat.")
        bar.nextMatch()
        XCTAssertEqual(bar.lastAnnouncement?.string, counter(3, 3) + ". mat. The cat sat on the mat.")
    }

    func testAnnouncement_firstAndLastWord_clampTheSurroundingText() {
        let text = "one two three four five six seven eight nine ten"
        let (first, _, _) = startSearch(text: text, query: "one")
        XCTAssertEqual(
            first.accessibleResultsText(language: nil)?.string,
            counter(1, 1) + ". one. one two three four five six"
        )
        let (last, _, _) = startSearch(text: text, query: "ten")
        XCTAssertEqual(
            last.accessibleResultsText(language: nil)?.string,
            counter(1, 1) + ". ten. five six seven eight nine ten"
        )
    }

    func testAnnouncement_lineBreak_isNeverSpokenAsANewline() {
        // Foundation ends a sentence at a line break, so the piece stays on the match's
        // line and no line break reaches the spoken text.
        let (bar, _, _) = startSearch(text: "The cat sat\non the mat.", query: "cat")
        let spoken = bar.accessibleResultsText(language: nil)?.string
        XCTAssertEqual(spoken, counter(1, 1) + ". cat. The cat sat")
        XCTAssertEqual(spoken?.contains("\n"), false)
    }

    func testAnnouncement_emoji_speaksTheMatchWithoutCrashing() {
        let (bar, _, _) = startSearch(text: "Hello 😀 world.", query: "😀")
        XCTAssertEqual(bar.accessibleResultsText(language: nil)?.string, counter(1, 1) + ". 😀")
    }

    func testAnnouncement_typingSpeaksPositionOnly_whileTheLabelKeepsTheFullText() {
        let (bar, _, _) = startSearch(text: "The cat sat on the mat.", query: "cat")
        // Typing announces only the position, so the full text never talks over it.
        XCTAssertEqual(bar.lastAnnouncement?.string, counter(1, 1))
        // The counter can be read again, so its label always carries the full version.
        XCTAssertEqual(
            bar.resultsLabel.accessibilityAttributedLabel?.string,
            counter(1, 1) + ". cat. The cat sat on the mat."
        )
    }

    func testAnnouncement_steppingSpeaksTheFullText() {
        let (bar, _, _) = startSearch(text: "The cat sat on the mat.", query: "cat")
        bar.nextMatch()
        XCTAssertEqual(bar.lastAnnouncement?.string, counter(1, 1) + ". cat. The cat sat on the mat.")
    }

    func testAnnouncement_returnKey_readsTheCurrentMatchInFull() {
        let (bar, _, field) = startSearch(text: "The cat sat on the mat.", query: "cat")
        XCTAssertEqual(bar.lastAnnouncement?.string, counter(1, 1))
        bar.searchBarSearchButtonClicked(field)
        XCTAssertEqual(bar.lastAnnouncement?.string, counter(1, 1) + ". cat. The cat sat on the mat.")
    }

    func testAnnouncement_searchFromCode_speaksTheFullText() {
        let bar = TextSearchBar()
        let textView = UITextView()
        textView.text = "The cat sat on the mat."
        bar.attach(to: textView)
        bar.search("cat")
        XCTAssertEqual(bar.lastAnnouncement?.string, counter(1, 1) + ". cat. The cat sat on the mat.")
    }

    func testAnnouncement_oneMatch_nextSpeaksItAgain() {
        let (bar, _, _) = startSearch(text: "The cat sat on the mat.", query: "cat")
        XCTAssertEqual(bar.lastAnnouncement?.string, counter(1, 1))
        bar.nextMatch() // one match: the index stays, but the full text is spoken again
        XCTAssertEqual(bar.lastAnnouncement?.string, counter(1, 1) + ". cat. The cat sat on the mat.")
    }

    func testAnnouncement_textViewLanguage_tagsOnlyTheWordAndSentence() throws {
        let bar = TextSearchBar()
        let textView = UITextView()
        textView.text = "Le chat dort sur le tapis."
        textView.accessibilityLanguage = "fr"
        bar.attach(to: textView)
        bar.search("chat")
        let full = try XCTUnwrap(bar.lastAnnouncement)
        // The position keeps the bar's own voice (no tag); the word carries the text's.
        XCTAssertNil(full.attribute(.accessibilitySpeechLanguage, at: 0, effectiveRange: nil))
        let wordLocation = (full.string as NSString).range(of: "chat").location
        XCTAssertEqual(
            full.attribute(.accessibilitySpeechLanguage, at: wordLocation, effectiveRange: nil) as? String,
            "fr"
        )
    }

    func testAnnouncement_noTextViewLanguage_addsNoLanguageTag() throws {
        let (bar, _, _) = startSearch(text: "The cat sat on the mat.", query: "cat")
        let full = try XCTUnwrap(bar.accessibleResultsText(language: nil))
        let wordLocation = (full.string as NSString).range(of: "cat").location
        XCTAssertNil(full.attribute(.accessibilitySpeechLanguage, at: wordLocation, effectiveRange: nil))
    }

    func testAnnouncement_endSearch_clearsTheSpokenLabel() {
        let (bar, _, _) = startSearch(text: "The cat sat on the mat.", query: "cat")
        XCTAssertNotNil(bar.lastAnnouncement)
        bar.endSearch()
        XCTAssertNil(bar.lastAnnouncement)
        XCTAssertNil(bar.resultsLabel.accessibilityAttributedLabel)
    }

    // MARK: - Reaching the controls: a "Search" heading for the rotor

    func testAccessibility_whileSearching_leadsWithASearchHeadingThenTheControls() {
        let bar = TextSearchBar()
        bar.attach(to: UITextView())
        bar.beginSearch()
        let elements = bar.accessibilityElements
        XCTAssertEqual(elements?.count, 5)
        let heading = elements?.first as? UIAccessibilityElement
        XCTAssertTrue(heading?.accessibilityTraits.contains(.header) ?? false)
        XCTAssertEqual(heading?.accessibilityLabel, localized("search.open"))
        // The field and the previous, next and close controls follow in reading order.
        XCTAssertIdentical(elements?[1] as AnyObject, bar.arrangedSubviews[1]) // search field
        XCTAssertIdentical(elements?[2] as AnyObject, bar.arrangedSubviews[2]) // previous
        XCTAssertIdentical(elements?[3] as AnyObject, bar.arrangedSubviews[3]) // next
        XCTAssertIdentical(elements?[4] as AnyObject, bar.arrangedSubviews[4]) // close
    }

    func testAccessibility_whenCollapsed_exposesNoSearchHeading() {
        let bar = TextSearchBar()
        bar.attach(to: UITextView())
        // Collapsed: default traversal, so no custom elements and no heading.
        XCTAssertNil(bar.accessibilityElements)
    }

    func testAccessibility_endingTheSearch_dropsTheSearchHeading() {
        let bar = TextSearchBar()
        bar.attach(to: UITextView())
        bar.beginSearch()
        XCTAssertNotNil(bar.accessibilityElements)
        bar.endSearch()
        XCTAssertNil(bar.accessibilityElements)
    }

    func testAccessibility_collapsed_keepsAnAppSetElementListButSearchingOverridesIt() {
        let bar = TextSearchBar()
        bar.attach(to: UITextView())
        let custom = [UIAccessibilityElement(accessibilityContainer: bar)]
        bar.accessibilityElements = custom
        // Collapsed: a host that manages the bar's elements itself is honored.
        XCTAssertEqual(bar.accessibilityElements?.count, 1)
        bar.beginSearch()
        // Searching: the bar owns its order (heading plus the four controls).
        XCTAssertEqual(bar.accessibilityElements?.count, 5)
    }
}

/// A minimal host wiring the bar into the responder chain the way the docs show, so a
/// test can drive the key commands through a real view controller.
@MainActor
private final class KeyCommandHostViewController: UIViewController {
    let bar = TextSearchBar()
    override var keyCommands: [UIKeyCommand]? { bar.searchKeyCommands }
    @objc func beginSearch() { bar.beginSearch() }
    @objc func nextMatch() { bar.nextMatch() }
    @objc func previousMatch() { bar.previousMatch() }
}

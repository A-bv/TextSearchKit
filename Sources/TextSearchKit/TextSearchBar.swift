import UIKit

/// The package's own resource bundle. Internal so tests can read its localizations.
enum TextSearchKitResources {
    static let bundle = Bundle.module
}

/// Looks up a TextSearchKit UI string from the package's bundle.
private func localized(_ key: String, comment: String = "") -> String {
    NSLocalizedString(key, bundle: TextSearchKitResources.bundle, comment: comment)
}

/// A drop-in search bar for any `UITextView`. Starts collapsed as a magnifying-glass
/// button and expands leftward into the full search UI when tapped.
///
/// Minimum setup:
/// ```swift
/// let bar = TextSearchBar()
/// bar.attach(to: textView)
/// // place bar and bar.resultsLabel anywhere in your layout
/// ```
@MainActor
public final class TextSearchBar: UIStackView {

    /// The placeholder, accent color, and keyboard type for the bar. The other UI
    /// strings (button labels, the counter, key-command titles) are not configurable;
    /// they ship in English and French from the package bundle.
    public struct Configuration {
        /// The search field's placeholder text.
        public var placeholder: String
        /// Tints the buttons and the match highlight.
        public var accentColor: UIColor
        /// Keyboard shown for the search field. Defaults to `.default`.
        public var keyboardType: UIKeyboardType

        /// The localized default placeholder ("Search …" in English).
        public static var defaultPlaceholder: String { localized("search.placeholder") }

        public init(
            placeholder: String = Configuration.defaultPlaceholder,
            accentColor: UIColor = .systemBlue,
            keyboardType: UIKeyboardType = .default
        ) {
            self.placeholder = placeholder
            self.accentColor = accentColor
            self.keyboardType = keyboardType
        }
    }

    private enum Constants {
        // 44pt is Apple's minimum tap target (HIG). The SF Symbol glyph keeps its
        // own size; the extra space becomes tappable area, not a bigger icon.
        static let buttonSide: CGFloat = 44
        static let stackSpacing: CGFloat = 4
        static let expandDuration: TimeInterval = 0.38
        static let expandDamping: CGFloat = 0.82
        static let iconOutDuration: TimeInterval = 0.14
        static let iconInDuration: TimeInterval = 0.42
        static let iconInDamping: CGFloat = 0.48
        static let iconInVelocity: CGFloat = 0.9
        static let iconRotation: CGFloat = .pi / 3
    }

    private let configuration: Configuration

    /// A symbol image sized to the body text style, so control glyphs track Dynamic Type.
    private static func symbolImage(_ name: String) -> UIImage? {
        UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(textStyle: .body))
    }

    // Always-visible toggle: magnifyingglass when idle, xmark.circle.fill when active
    private lazy var toggleButton: UIButton = {
        let btn = UIButton(type: .system)
        btn.setImage(Self.symbolImage("magnifyingglass"), for: .normal)
        btn.tintColor = configuration.accentColor
        btn.accessibilityLabel = localized("search.open")
        btn.addTarget(self, action: #selector(handleToggle), for: .touchUpInside)
        btn.translatesAutoresizingMaskIntoConstraints = false
        return btn
    }()

    private lazy var searchField: UISearchBar = {
        let bar = UISearchBar()
        bar.searchBarStyle = .minimal
        bar.placeholder = configuration.placeholder
        bar.autocorrectionType = .no
        bar.spellCheckingType = .no
        bar.keyboardType = configuration.keyboardType
        bar.smartDashesType = .no
        bar.smartQuotesType = .no
        // The stock placeholder gray is about 3.2:1 on white, below the 4.5:1 WCAG AA
        // text minimum. Draw the hint in a darker gray (lighter in dark mode) that
        // clears 4.5:1 against the field in both appearances.
        let hintColor = UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(white: 0.70, alpha: 1)
                : UIColor(white: 0.40, alpha: 1)
        }
        bar.searchTextField.attributedPlaceholder = NSAttributedString(
            string: configuration.placeholder,
            attributes: [.foregroundColor: hintColor]
        )
        bar.translatesAutoresizingMaskIntoConstraints = false
        return bar
    }()

    private lazy var prevButton: UIButton = {
        let btn = UIButton(type: .system)
        btn.setImage(Self.symbolImage("chevron.up"), for: .normal)
        btn.tintColor = configuration.accentColor
        btn.accessibilityLabel = localized("search.previous")
        btn.isEnabled = false
        btn.addTarget(self, action: #selector(previousMatch), for: .touchUpInside)
        btn.translatesAutoresizingMaskIntoConstraints = false
        return btn
    }()

    private lazy var nextButton: UIButton = {
        let btn = UIButton(type: .system)
        btn.setImage(Self.symbolImage("chevron.down"), for: .normal)
        btn.tintColor = configuration.accentColor
        btn.accessibilityLabel = localized("search.next")
        btn.isEnabled = false
        btn.addTarget(self, action: #selector(nextMatch), for: .touchUpInside)
        btn.translatesAutoresizingMaskIntoConstraints = false
        return btn
    }()

    // Fills the leading slack so the bar's controls sit at the trailing edge.
    // This is what lets the collapsed 🔍 expand leftward inside any full-width
    // container, so callers don't have to add a spacer of their own.
    private let spacer: UIView = {
        let view = UIView()
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }()

    /// "X of Y" counter. A plain `UILabel`; place it anywhere in your layout.
    public let resultsLabel: UILabel = {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .footnote)
        label.adjustsFontForContentSizeCategory = true
        label.isHidden = true
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private weak var textView: UITextView?
    private var isActive = false
    /// The SF Symbol currently shown on the toggle button. Internal so a test can
    /// confirm that a fast open/close settles on the right icon.
    private(set) var toggleSymbolName = "magnifyingglass"
    /// Bumped on each `morphIcon` call so a superseded animation's completion knows
    /// not to apply its now-stale icon.
    private var morphGeneration = 0
    /// The text view's `isEditable` before search began, so closing search restores
    /// it instead of unconditionally re-enabling editing on a read-only text view.
    private var wasEditable = true
    private var currentMatches: [MatchResult] = []
    private var currentMatchIndex: Int = 0
    /// The text when the matches were last computed, so navigation can tell the text
    /// changed out of band (even to the same length) and re-run instead of stepping
    /// with stale ranges.
    private var matchesText = ""
    /// The match range currently drawn as active, so a step restyles only it and the
    /// newly active match instead of every match.
    private var activeMatchRange: NSRange?
    /// The last text handed to VoiceOver as an announcement, so tests can read what a
    /// VoiceOver user would hear. `nil` until the first announcement and after the
    /// search ends.
    private(set) var lastAnnouncement: NSAttributedString?
    /// A VoiceOver-only landmark, exposed only while a search is open, so the Headings
    /// rotor can reach the bar and its controls from anywhere on the screen. It has no
    /// visual form and does not change the layout or the public API.
    private lazy var headingElement: UIAccessibilityElement = {
        let element = UIAccessibilityElement(accessibilityContainer: self)
        element.accessibilityTraits = .header
        return element
    }()

    /// Fired when search mode starts (`true`) or ends (`false`).
    public var onActiveChange: ((Bool) -> Void)?

    /// Whether the bar is currently open for searching.
    public var isSearching: Bool { isActive }

    /// How many matches the current query has, or 0 when the bar is closed.
    public var matchCount: Int { currentMatches.count }

    /// The active match's 1-based position, or `nil` when there are no matches.
    public var currentMatchNumber: Int? { currentMatches.isEmpty ? nil : currentMatchIndex + 1 }

    public init(configuration: Configuration = Configuration()) {
        self.configuration = configuration
        super.init(frame: .zero)
        axis = .horizontal
        spacing = Constants.stackSpacing
        alignment = .center
        distribution = .fill
        translatesAutoresizingMaskIntoConstraints = false

        // spacer is leftmost, toggleButton rightmost: the bar keeps its controls
        // at the trailing edge and grows leftward as it expands.
        [spacer, searchField, prevButton, nextButton, toggleButton].forEach(addArrangedSubview)
        searchField.delegate = self
        // While expanded, the search field (not the spacer) should soak up width.
        searchField.setContentHuggingPriority(
            UILayoutPriority(UILayoutPriority.defaultLow.rawValue - 1),
            for: .horizontal
        )

        // Start collapsed
        searchField.isHidden = true
        prevButton.isHidden = true
        nextButton.isHidden = true

        // 44pt is the floor; the button can grow if a Dynamic-Type-scaled icon
        // needs more room.
        let side = Constants.buttonSide
        NSLayoutConstraint.activate([
            toggleButton.widthAnchor.constraint(greaterThanOrEqualToConstant: side),
            toggleButton.heightAnchor.constraint(greaterThanOrEqualToConstant: side),
            prevButton.widthAnchor.constraint(greaterThanOrEqualToConstant: side),
            prevButton.heightAnchor.constraint(greaterThanOrEqualToConstant: side),
            nextButton.widthAnchor.constraint(greaterThanOrEqualToConstant: side),
            nextButton.heightAnchor.constraint(greaterThanOrEqualToConstant: side),
        ])

        // The control glyphs track Dynamic Type, but past a point the three buttons
        // grow enough to squeeze the search field until the typed text is clipped to a
        // couple of letters. Cap their size so the field keeps room for what the user
        // types; the text in the text view itself still scales without limit.
        // (maximumContentSizeCategory is iOS 15+.)
        if #available(iOS 15.0, *) {
            [toggleButton, prevButton, nextButton].forEach {
                $0.maximumContentSizeCategory = .accessibilityMedium
            }
        }
    }

    public required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - API

    /// Connect the bar to a text view; the bar keeps a weak reference and drives it.
    /// If a search is open on a previous text view, it is ended first, so that view
    /// is left editable and unhighlighted.
    public func attach(to textView: UITextView) {
        if isActive { endSearch() }
        self.textView = textView
    }

    /// Expand the bar programmatically, e.g. from a nav-bar button or key command.
    /// Call `endSearch()` before replacing the text view's text while a search is
    /// open, or leftover highlight styling can remain on the new text.
    @objc public func beginSearch() {
        guard !isActive else { return }
        isActive = true
        wasEditable = textView?.isEditable ?? true
        textView?.isEditable = false
        toggleButton.accessibilityLabel = localized("search.close")

        morphIcon(to: "xmark.circle.fill")

        let revealed: [UIView] = [searchField, prevButton, nextButton]
        revealed.forEach { $0.alpha = 0 }
        // Collapse the spacer so the search field, not the spacer, soaks up the
        // freed width; otherwise the field lays out at zero width.
        let reveal = {
            self.spacer.isHidden = true
            revealed.forEach {
                $0.isHidden = false
                $0.alpha = 1
            }
            self.layoutIfNeeded()
        }
        let focus = {
            guard self.isActive else { return }
            self.searchField.becomeFirstResponder()
        }
        if UIAccessibility.isReduceMotionEnabled {
            reveal()
            focus()
        } else {
            let animator = UIViewPropertyAnimator(
                duration: Constants.expandDuration, dampingRatio: Constants.expandDamping, animations: reveal
            )
            animator.addCompletion { _ in focus() }
            animator.startAnimation()
        }

        onActiveChange?(true)
    }

    /// Run a search for `query` from code: expands the bar (showing the keyboard) if
    /// it isn't already, fills the search field, highlights every match, and moves to
    /// the first one. An empty `query` clears the current search. Call `endSearch()`
    /// before replacing the text view's text while a search is open.
    public func search(_ query: String) {
        if !isActive { beginSearch() }
        searchField.text = query
        runSearch(query: query, announceFull: true)
    }

    // MARK: - Navigation

    /// Key commands for Cmd+F / Cmd+G / Cmd+Shift+G. They fire through the responder
    /// chain, so the view controller must return them from `keyCommands` *and*
    /// implement `beginSearch`, `nextMatch` and `previousMatch` to forward to the bar,
    /// which is not itself in the chain while the text view is focused.
    /// ```swift
    /// override var keyCommands: [UIKeyCommand]? { searchBar.searchKeyCommands }
    /// @objc func beginSearch() { searchBar.beginSearch() }
    /// @objc func nextMatch() { searchBar.nextMatch() }
    /// @objc func previousMatch() { searchBar.previousMatch() }
    /// ```
    public var searchKeyCommands: [UIKeyCommand] {
        let find = UIKeyCommand(input: "f", modifierFlags: .command, action: #selector(beginSearch))
        find.discoverabilityTitle = localized("search.command.find")
        let next = UIKeyCommand(input: "g", modifierFlags: .command, action: #selector(nextMatch))
        next.discoverabilityTitle = localized("search.command.next")
        let prev = UIKeyCommand(input: "g", modifierFlags: [.command, .shift], action: #selector(previousMatch))
        prev.discoverabilityTitle = localized("search.command.previous")
        return [find, next, prev]
    }

    /// Move to the next match, wrapping to the first after the last. Does nothing
    /// when there are no matches.
    @objc public func nextMatch() {
        guard !currentMatches.isEmpty else { return }
        currentMatchIndex = (currentMatchIndex + 1) % currentMatches.count
        applyCurrentMatch()
    }

    /// Move to the previous match, wrapping to the last before the first. Does
    /// nothing when there are no matches.
    @objc public func previousMatch() {
        guard !currentMatches.isEmpty else { return }
        currentMatchIndex = (currentMatchIndex - 1 + currentMatches.count) % currentMatches.count
        applyCurrentMatch()
    }

    /// Runs the search for `query` against the current text: highlights matches,
    /// records them, and moves to the first one.
    /// `announceFull` is false while the user is typing: `runSearch` runs at every
    /// letter, so VoiceOver hears only the position and the full match text does not
    /// talk over the typing. It is true when the search is driven from code.
    private func runSearch(query: String, announceFull: Bool) {
        guard let textView else { return }
        currentMatchIndex = 0
        // One regex pass: highlight returns the ranges it applied, reused as the match set.
        let ranges = textView.highlight(query: query, color: configuration.accentColor)
        currentMatches = ranges.map(MatchResult.init)
        matchesText = textView.text ?? ""
        // highlight() has just drawn every match inactive, so only the first needs
        // emphasizing; there is no prior active match to reset.
        activeMatchRange = nil
        if let first = ranges.first {
            textView.updateActiveMatch(from: nil, to: first, color: configuration.accentColor)
            activeMatchRange = first
            textView.scrollRangeToVisible(first)
        }
        updateResultsLabel(announceFull: announceFull)
    }

    private func applyCurrentMatch() {
        guard let textView, !currentMatches.isEmpty else { return }
        // If the text changed out from under us the cached ranges are stale, even
        // when the new text has the same length; re-run against the current text.
        guard textView.text == matchesText else {
            runSearch(query: searchField.text ?? "", announceFull: true)
            return
        }
        let active = currentMatches[currentMatchIndex].range
        textView.updateActiveMatch(from: activeMatchRange, to: active, color: configuration.accentColor)
        activeMatchRange = active
        textView.scrollRangeToVisible(active)
        updateResultsLabel(announceFull: true)
    }

    /// Collapse the bar programmatically, the counterpart to `beginSearch`.
    /// Restores the text view's editability, clears highlights, and animates closed.
    @objc public func endSearch() {
        guard isActive else { return }
        isActive = false
        currentMatches = []
        currentMatchIndex = 0
        activeMatchRange = nil
        searchField.text = ""
        textView?.highlight(query: "", color: configuration.accentColor)
        textView?.isEditable = wasEditable
        resultsLabel.isHidden = true
        // The counter is gone, so drop its spoken label and the recorded announcement.
        resultsLabel.accessibilityLabel = nil
        resultsLabel.accessibilityAttributedLabel = nil
        lastAnnouncement = nil
        toggleButton.accessibilityLabel = localized("search.open")

        morphIcon(to: "magnifyingglass")

        // Bring the spacer back so the collapsed bar pins the toggle to the
        // trailing edge again.
        let collapse = {
            self.spacer.isHidden = false
            [self.searchField, self.prevButton, self.nextButton].forEach {
                $0.alpha = 0
                $0.isHidden = true
            }
            self.layoutIfNeeded()
        }
        let restoreAlpha = {
            [self.searchField, self.prevButton, self.nextButton].forEach { $0.alpha = 1 }
        }
        if UIAccessibility.isReduceMotionEnabled {
            collapse()
            restoreAlpha()
        } else {
            let animator = UIViewPropertyAnimator(
                duration: Constants.expandDuration, dampingRatio: Constants.expandDamping, animations: collapse
            )
            animator.addCompletion { _ in restoreAlpha() }
            animator.startAnimation()
        }

        onActiveChange?(false)
        // Dismiss the keyboard by resigning only the bar's own field, so another
        // first responder in the host's window keeps its keyboard.
        searchField.resignFirstResponder()
    }

    // MARK: - Private

    @objc private func handleToggle() {
        if isActive { endSearch() } else { beginSearch() }
    }

    /// While searching, lead with a "Search" heading so VoiceOver's Headings rotor can
    /// jump to the bar, then the field and the previous, next and close controls follow
    /// in reading order. Collapsed, this defers to whatever the app set (or the default
    /// traversal), so a host that manages the bar's elements itself is not overridden.
    public override var accessibilityElements: [Any]? {
        get {
            guard isActive else { return super.accessibilityElements }
            headingElement.accessibilityLabel = localized("search.open")
            headingElement.accessibilityFrameInContainerSpace =
                CGRect(x: 0, y: 0, width: 1, height: max(bounds.height, 1))
            return [headingElement, searchField, prevButton, nextButton, toggleButton]
        }
        set { super.accessibilityElements = newValue }
    }

    private func updateResultsLabel(announceFull: Bool) {
        let hasMatches = !currentMatches.isEmpty
        prevButton.isEnabled = hasMatches
        nextButton.isEnabled = hasMatches
        guard let query = searchField.text, !query.isEmpty else {
            resultsLabel.isHidden = true
            resultsLabel.accessibilityLabel = nil
            resultsLabel.accessibilityAttributedLabel = nil
            return
        }
        resultsLabel.isHidden = false
        // The visible counter stays short: "1 of 80" or "No matches".
        let position = hasMatches
            ? String(format: localized("search.results"), currentMatchIndex + 1, currentMatches.count)
            : localized("search.noMatches")
        resultsLabel.text = position

        // The counter can be read again at any time, so its spoken label always
        // carries the full version: position, the matched word, and the text around
        // it. An announcement is gone if missed, so it carries the full version only
        // when the user moved deliberately; while typing it stays the short position.
        let full = accessibleResultsText(language: textView?.accessibilityLanguage)
            ?? NSAttributedString(string: position)
        resultsLabel.accessibilityAttributedLabel = full
        announce(announceFull ? full : NSAttributedString(string: position))
    }

    /// Hands `text` to VoiceOver and records it so tests can read what was spoken.
    private func announce(_ text: NSAttributedString) {
        lastAnnouncement = text
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    /// What VoiceOver should read for the current state: the position, then the whole
    /// word that contains the current match, then a short piece of the sentence around
    /// it so the user hears which word is current and where it sits. Returns just the
    /// position when the word stands alone, "No matches" when nothing matched, and
    /// `nil` when the query is empty. When `language` is set (the text view's
    /// `accessibilityLanguage`), the word and the surrounding text are tagged with it
    /// so they are not read in the bar's own voice; the position keeps the bar's voice.
    func accessibleResultsText(language: String?) -> NSAttributedString? {
        guard let query = searchField.text, !query.isEmpty else { return nil }
        guard !currentMatches.isEmpty else {
            return NSAttributedString(string: localized("search.noMatches"))
        }
        let position = String(format: localized("search.results"), currentMatchIndex + 1, currentMatches.count)
        let result = NSMutableAttributedString(string: position)

        let text = matchesText as NSString
        let matchRange = currentMatches[currentMatchIndex].range
        guard matchRange.location != NSNotFound, NSMaxRange(matchRange) <= text.length else {
            return result
        }
        let wordRange = Self.wordRange(containing: matchRange, in: text)
        let word = text.substring(with: wordRange)
        let snippet = Self.contextSnippet(for: matchRange, in: text)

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

    /// Spins the icon down to nothing, swaps the symbol, then springs back in.
    /// With Reduce Motion on, the symbol is swapped with no rotation or spring.
    private func morphIcon(to systemName: String) {
        morphGeneration += 1
        let generation = morphGeneration
        guard !UIAccessibility.isReduceMotionEnabled else {
            toggleButton.transform = .identity
            toggleButton.alpha = 1
            toggleButton.setImage(Self.symbolImage(systemName), for: .normal)
            toggleSymbolName = systemName
            return
        }
        UIView.animate(withDuration: Constants.iconOutDuration, delay: 0, options: .curveEaseIn) {
            self.toggleButton.transform = CGAffineTransform(scaleX: 0.01, y: 0.01)
                .rotated(by: Constants.iconRotation)
            self.toggleButton.alpha = 0
        } completion: { _ in
            // A newer morph superseded this one, so applying its icon would show the
            // wrong symbol after a fast open/close; leave the latest morph in charge.
            guard generation == self.morphGeneration else { return }
            self.toggleButton.setImage(Self.symbolImage(systemName), for: .normal)
            self.toggleSymbolName = systemName
            self.toggleButton.transform = CGAffineTransform(scaleX: 0.01, y: 0.01)
                .rotated(by: -Constants.iconRotation)
            self.toggleButton.alpha = 1
            UIView.animate(
                withDuration: Constants.iconInDuration,
                delay: 0,
                usingSpringWithDamping: Constants.iconInDamping,
                initialSpringVelocity: Constants.iconInVelocity,
                options: []
            ) {
                self.toggleButton.transform = .identity
            }
        }
    }
}

// MARK: - UISearchBarDelegate

/// The bar is its own search field's delegate. These methods are public only to
/// satisfy `UISearchBarDelegate`; they are not meant to be called directly.
extension TextSearchBar: UISearchBarDelegate {
    public func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        runSearch(query: searchText, announceFull: false)
    }

    public func searchBarTextDidBeginEditing(_ searchBar: UISearchBar) {
        textView?.isEditable = false
    }

    public func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchField.resignFirstResponder()
        // The user asked for this match on purpose, so read it in full now.
        updateResultsLabel(announceFull: true)
    }
}

# TextSearchKit

**A search bar for a UIKit text view that highlights matches as you type, counts them, and steps through them.**

[![CI](https://github.com/A-bv/TextSearchKit/actions/workflows/ci.yml/badge.svg)](https://github.com/A-bv/TextSearchKit/actions/workflows/ci.yml)
![Swift 5.9](https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white)
![iOS 13+](https://img.shields.io/badge/iOS-13%2B-007AFF?logo=apple&logoColor=white)
![SPM](https://img.shields.io/badge/SPM-compatible-success)
[![License: MIT](https://img.shields.io/badge/License-MIT-lightgrey)](LICENSE)

TextSearchKit gives a `UITextView` an in-app find bar on **iOS 15 and below**, where UIKit has no built-in one (the system find bar, [`UIFindInteraction`](https://developer.apple.com/documentation/uikit/uifindinteraction), arrived in iOS 16).

<p align="center">
  <img src=".github/demo.gif" alt="Typing a query and stepping through highlighted matches" width="380">
</p>

## Install

In Xcode, **File ▸ Add Package Dependencies…** and paste:

```
https://github.com/A-bv/TextSearchKit
```

## Usage

Attach the bar to your text view and place it, with its results label, in your layout. The bar, text view, and results label are ordinary views, so arrange them however your screen needs (the demo above puts the bar below the text).

```swift
import UIKit
import TextSearchKit

final class ViewController: UIViewController {
    private let textView = UITextView()
    private let searchBar = TextSearchBar()

    override func viewDidLoad() {
        super.viewDidLoad()
        searchBar.attach(to: textView)

        let stack = UIStackView(arrangedSubviews: [searchBar, textView, searchBar.resultsLabel])
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
        ])
    }
}
```

Tap the magnifying-glass button to expand the search bar, search for any word, navigate matches with the arrows, then collapse it back to the button. You can also drive it in code: `search("term")` opens the bar (showing the keyboard) and runs a query, `beginSearch()` / `endSearch()` open and close the bar, `nextMatch()` / `previousMatch()` step through matches and wrap around, and `onActiveChange` fires when search opens or closes. `isSearching`, `matchCount`, and `currentMatchNumber` report the current state.

### Keyboard shortcuts

The shortcuts in `searchKeyCommands` act through the responder chain, so the view controller that shows the text view returns them and forwards each action to the bar:

```swift
override var keyCommands: [UIKeyCommand]? { searchBar.searchKeyCommands }

@objc func beginSearch() { searchBar.beginSearch() }
@objc func nextMatch() { searchBar.nextMatch() }
@objc func previousMatch() { searchBar.previousMatch() }
```

`Cmd+F` opens search, `Cmd+G` and `Cmd+Shift+G` step forward and back.

### Highlight without the bar

Use the Engine on its own, without the bar:

```swift
textView.highlight(query: "swift")     // highlight every match, returns the ranges
textView.highlight(query: "")          // clear the highlight
textView.matchPositions(for: "swift")
textView.scrollToFirstMatch(of: "swift")
```

Clear the highlight (an empty query) before you change the text: the Engine does not track edits made while matches are showing. If you replace the text in code, call `endSearch()` first.

## Customization

```swift
let searchBar = TextSearchBar(configuration: .init(
    placeholder: "Find",
    accentColor: .systemIndigo,
    keyboardType: .default
))
```

The accent color tints the buttons and the highlight.

## Behavior

- Matching is literal and case-insensitive, but accent- and form-sensitive: `é` does not match `e`, and a differently composed `é` may not match. Matches never overlap, and a whitespace-only query highlights nothing.
- Fonts, links, and other attributes are preserved; a match's text and background colors are replaced while it is highlighted, then restored when the search clears.
- Editing pauses during a search and is restored on close, so a read-only text view stays read-only.

## Accessibility

Covered by tests, but not reviewed against WCAG 2.1 AA.

- 44pt minimum tap targets, and controls scale with Dynamic Type.
- VoiceOver announces the "X of Y" position as you step through matches, or "No matches" when a query finds nothing.
- Match text color is chosen for at least 4.5:1 contrast against the color each match actually shows, in light and dark. A translucent or clear text view background is assumed to sit over the system background, since the real backdrop behind the view is unknown.
- Right-to-left layouts mirror correctly.
- Honors Reduce Motion: the open and close animation and the icon's spin are skipped when it is on.
- Not checked: VoiceOver on a device, and the contrast of the icons and the placeholder, which depends on your accent color.

## Localization

The placeholder is configurable through `Configuration`. The other UI strings (button labels, the counter, key-command titles) ship in English and French from the package's own bundle. iOS shows French only when the host app itself supports French, or sets `CFBundleAllowMixedLocalizations`.

## Architecture

The library has no app, no storage, no networking and no dependencies. The code has two public parts:

- **Engine** finds the matches in the text view and colors them.
  - e.g. `highlight(query:color:activeRange:)`, in an extension of `UITextView`.
- **Bar** shows the search field and its buttons, and asks the Engine to highlight at each change in the field.
  - e.g. `TextSearchBar`, a `UIStackView` subclass, which shows "2 of 5" in `resultsLabel`.

Design choices:

- **One direction:** the Bar calls the Engine and the Engine never calls the Bar, so the Engine [works without the Bar](#highlight-without-the-bar).
- **Matching:** one regular expression finds every match.
- **Highlight:** the Engine adds color attributes to the matched ranges and changes no character.
- **Restoring:** each matched range stores its original attributes, so removing the highlight puts them back.
- **Current match:** the accent color is at full strength on the current match and dimmed on the others.
- **Text color:** a match's text is black or white, whichever contrasts more with its highlight. The contrast is measured on the highlight as it shows over the text view's background.
- **Local state:** the Bar keeps the ranges the Engine returns and the current match, so the counter and the highlight come from the same search.
- **Stepping:** moving to the next or previous match recolors the matches without a new search, unless the text has changed.
- **Weak reference:** the Bar's reference to the text view is weak, so the Bar does not keep the text view in memory.
- **Concurrency:** the Bar and the Engine run on the main thread (`@MainActor`), except the matching, which reads no view and can run on any thread (`nonisolated`).

## Tests

```sh
xcodebuild test -scheme TextSearchKit -destination 'platform=iOS Simulator,name=iPhone 17'
```

The tests cover matching, highlighting and its contrast, and the bar's state and key command set. The delivery of the key commands through the responder chain is not tested.

## License

MIT. See [LICENSE](LICENSE).

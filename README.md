# TextSearchKit

A drop-in find-and-highlight bar for `UITextView`. Attach `TextSearchBar` to any text view: it highlights matches as you type, counts them, steps through them, and restores your text's formatting when the search clears. No dependencies.

[![CI](https://github.com/A-bv/TextSearchKit/actions/workflows/ci.yml/badge.svg)](https://github.com/A-bv/TextSearchKit/actions/workflows/ci.yml)
![Swift 5.9](https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white)
![iOS 13+](https://img.shields.io/badge/iOS-13%2B-007AFF?logo=apple&logoColor=white)
![SPM](https://img.shields.io/badge/SPM-compatible-success)
[![License: MIT](https://img.shields.io/badge/License-MIT-lightgrey)](LICENSE)

<p align="center">
  <img src=".github/demo.gif" alt="Typing a query and stepping through highlighted matches" width="380">
</p>

## Why this exists

TextSearchKit lets users search text in a `UITextView` on **iOS 15 and below**, where there is no native option: a built-in find bar only arrived with iOS 16 ([`UIFindInteraction`](https://developer.apple.com/documentation/uikit/uifindinteraction)). It was extracted from an older app and kept rather than deleted, so projects on those targets still have it.

## Install

Swift Package Manager. In Xcode, **File ▸ Add Package Dependencies…** with:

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

Tap the magnifying-glass button to expand the search bar, search for any word, navigate matches with the arrows, then collapse it back to the button. You can also drive it in code: `search("term")` runs a query, `beginSearch()` / `endSearch()` open and close the bar, `nextMatch()` / `previousMatch()` step through matches and wrap around, and `onActiveChange` fires when search opens or closes.

### Keyboard shortcuts

`searchKeyCommands` provides `Cmd+F` / `Cmd+G` / `Cmd+Shift+G`. They act through the responder chain, so the view controller that shows the text view returns them and forwards each action to the bar:

```swift
override var keyCommands: [UIKeyCommand]? { searchBar.searchKeyCommands }

@objc func beginSearch() { searchBar.beginSearch() }
@objc func nextMatch() { searchBar.nextMatch() }
@objc func previousMatch() { searchBar.previousMatch() }
```

`Cmd+F` opens search, `Cmd+G` and `Cmd+Shift+G` step forward and back.

### Highlight without the bar

The engine is a `UITextView` extension you can use on its own:

```swift
textView.highlight(query: "swift")     // highlight every match, returns the ranges
textView.highlight(query: "")          // clear the highlight
textView.matchPositions(for: "swift")
textView.scrollToFirstMatch(of: "swift")
```

Clear the highlight before you change the text: the engine does not track edits made while matches are showing. `TextSearchBar` does this for you.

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

- Matching is literal and case-insensitive; a whitespace-only query highlights nothing.
- Fonts, links, and other attributes are preserved; a match's text and background colors are replaced while it is highlighted, then restored exactly when the search clears.
- Editing pauses during a search and is restored on close, so a read-only text view stays read-only.

## Accessibility

- 44pt minimum tap targets, and controls scale with Dynamic Type.
- VoiceOver announces the "X of Y" position as you step through matches.
- Right-to-left layouts mirror correctly.

## Localization

The placeholder is configurable through `Configuration`. The other UI strings (button labels, the counter, key-command titles) ship in English from the package's own bundle.

## License

MIT. See [LICENSE](LICENSE).

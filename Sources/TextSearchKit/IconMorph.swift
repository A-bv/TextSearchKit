import UIKit

/// Animates the bar's open/close button icon. The bar makes a plain button and hands it
/// here; told which symbol to show, this spins the current icon down to nothing, swaps
/// it, and springs the new one in, or swaps it plainly under Reduce Motion. The
/// animation and its timings live here; the bar only says which icon to show.
@MainActor
final class IconMorph {
    private enum Constants {
        static let outDuration: TimeInterval = 0.14
        static let inDuration: TimeInterval = 0.42
        static let inDamping: CGFloat = 0.48
        static let inVelocity: CGFloat = 0.9
        static let rotation: CGFloat = .pi / 3
    }

    private let button: UIButton
    /// The SF Symbol currently shown, so a test can confirm a fast swap settles right.
    private(set) var symbolName: String
    /// Bumped on each `morph` so a superseded animation's completion drops its stale icon.
    private var generation = 0

    init(button: UIButton, symbolName: String) {
        self.button = button
        self.symbolName = symbolName
    }

    /// Show `image` (the `named` symbol): spin the current icon down, swap it, then
    /// spring the new one in. With Reduce Motion on, swap it with no rotation or spring.
    func morph(to image: UIImage?, named name: String) {
        generation += 1
        let generation = self.generation
        guard !UIAccessibility.isReduceMotionEnabled else {
            button.transform = .identity
            button.alpha = 1
            button.setImage(image, for: .normal)
            symbolName = name
            return
        }
        UIView.animate(withDuration: Constants.outDuration, delay: 0, options: .curveEaseIn) {
            self.button.transform = CGAffineTransform(scaleX: 0.01, y: 0.01)
                .rotated(by: Constants.rotation)
            self.button.alpha = 0
        } completion: { _ in
            // A newer morph superseded this one, so applying its icon would show the
            // wrong symbol after a fast open/close; leave the latest morph in charge.
            guard generation == self.generation else { return }
            self.button.setImage(image, for: .normal)
            self.symbolName = name
            self.button.transform = CGAffineTransform(scaleX: 0.01, y: 0.01)
                .rotated(by: -Constants.rotation)
            self.button.alpha = 1
            UIView.animate(
                withDuration: Constants.inDuration,
                delay: 0,
                usingSpringWithDamping: Constants.inDamping,
                initialSpringVelocity: Constants.inVelocity,
                options: []
            ) {
                self.button.transform = .identity
            }
        }
    }
}

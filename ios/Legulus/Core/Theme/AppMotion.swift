import SwiftUI

/// Animation defaults. Use one of these instead of bespoke
/// `.easeInOut(duration: 0.25)`-style literals — that way a tweak to
/// the app's overall feel touches one file.
enum AppMotion {
    /// Micro-feedback (icon flip, badge toggle). Under 200ms so the
    /// motion never gets in the way of input.
    static let fast: Animation = .easeInOut(duration: 0.15)

    /// Default for state transitions (sheet open, list refresh).
    static let base: Animation = .easeInOut(duration: 0.25)

    /// Slower change for context shifts the user *should* notice
    /// (e.g. switching screens, large layout changes).
    static let slow: Animation = .easeInOut(duration: 0.4)

    /// Spring for natural button presses, FAB tap, drag-snap.
    static let spring: Animation = .interpolatingSpring(stiffness: 220, damping: 18)

    /// A photo flying between its thumbnail and full screen (photo
    /// viewer): quick, no overshoot, so the photo lands exactly on the
    /// thumbnail.
    static let photoZoom: Animation = .spring(duration: 0.28, bounce: 0)

    /// The photo flying back into its thumbnail: quicker than the way
    /// out, as in Apple Photos (about 110 ms to nine tenths of the way).
    static let photoZoomBack: Animation = .spring(duration: 0.2, bounce: 0)

    /// Finishing what a swipe started (the photo viewer's info panel):
    /// carries on at the finger's speed and comes to rest without
    /// overshooting. `initialVelocity` is relative to the distance still
    /// to go (1 = that distance per second), positive towards the target;
    /// a finger moving the other way starts it from rest instead of
    /// swinging out first.
    static func swipeFinish(initialVelocity: Double) -> Animation {
        .interpolatingSpring(duration: 0.35, bounce: 0, initialVelocity: min(max(initialVelocity, 0), 20))
    }

    /// Wraps an animation with the user's Reduce-Motion setting in
    /// mind. Pass the env value from
    /// `@Environment(\.accessibilityReduceMotion)` and use the result
    /// directly in `.animation(...)`.
    ///
    ///     @Environment(\.accessibilityReduceMotion) private var rm
    ///     .animation(AppMotion.respecting(.base, reduceMotion: rm), value: state)
    static func respecting(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}

import AppKit
import SwiftUI

public extension View {
    /// Opens the window with nothing focused: no focus ring and no text cursor until the person clicks or presses
    /// Tab. Use it on every window and sheet, except one whose only job is typing (a search or quick-add panel
    /// focuses its field on purpose).
    func noInitialFocus() -> some View {
        background(WindowHook())
    }

    /// A page centred in the window that scrolls when the window is too short for it. Use it on a page outside a
    /// List or Form that can grow (a banner, an error). Without it, the page's height becomes the window's smallest
    /// height: the columns are laid out taller than the window, and the sidebar slides under the toolbar or goes blank.
    func scrollsWhenTall() -> some View {
        modifier(ScrollsWhenTall())
    }

    /// Sizes a Form, List, or ScrollView to its content, up to `max` points. A Settings page or sheet then grows
    /// to fit, and scrolls only when its content is taller than `max`.
    @available(macOS 15, *)
    func fitsContent(max: CGFloat = 640) -> some View {
        modifier(FitsContent(max: max))
    }
}

struct ScrollsWhenTall: ViewModifier {
    func body(content: Content) -> some View {
        GeometryReader { proxy in
            ScrollView {
                content.frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

@available(macOS 15, *)
struct FitsContent: ViewModifier {
    var max: CGFloat
    @State private var height: CGFloat?

    func body(content: Content) -> some View {
        content
            // Only the content's own height: the insets change as the window resizes, which would start a
            // resize loop.
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentSize.height.rounded(.up)
            } action: { _, new in
                let updated = Self.nextHeight(current: height, measured: new)
                if updated != height { height = updated }
            }
            .frame(height: height.map { min($0, max) })
            .scrollBounceBehavior(.basedOnSize)
    }

    /// Computes the next height while ignoring transient `<= 0` measurements (such as empty dynamic `List`/`Form`
    /// transitions) so content never collapses to zero permanently.
    nonisolated static func nextHeight(current: CGFloat?, measured: CGFloat) -> CGFloat? {
        guard measured.isFinite else { return current }
        let rounded = measured.rounded(.up)
        guard rounded > 0 else { return current }
        if let current, abs(rounded - current) < 1 { return current }
        return rounded
    }
}

/// Focus-clearing decision helpers for `noInitialFocus()`, exposed internally for unit tests.
@MainActor
enum FocusBehavior {
    /// Returns true when `view` (or an immediate ancestor control) is an editable text input.
    static func isEditableTextInput(_ view: NSView?) -> Bool {
        var current = view
        while let candidate = current {
            if let textView = candidate as? NSTextView, textView.isEditable {
                return true
            }
            if let textField = candidate as? NSTextField, textField.isEditable {
                return true
            }
            current = candidate.superview
        }
        return false
    }

    /// Returns true if `noInitialFocus()` should clear the window's first responder.
    /// Avoids stripping focus when the user clicked directly inside an editable text field in `window`.
    static func shouldClearFocus(for window: NSWindow, event: NSEvent?) -> Bool {
        guard let event else { return true }
        let isMouseClick: Bool
        switch event.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            isMouseClick = true
        default:
            isMouseClick = false
        }
        guard isMouseClick, event.window === window || event.windowNumber == window.windowNumber else {
            return true
        }
        if let contentView = window.contentView {
            let pointInContent = contentView.convert(event.locationInWindow, from: nil)
            if isEditableTextInput(contentView.hitTest(pointInContent)) {
                return false
            }
        }
        if let text = window.firstResponder as? NSTextView, text.isEditable {
            return false
        }
        return true
    }
}

/// A zero-size view that reaches the NSWindow it sits in.
private struct WindowHook: NSViewRepresentable {
    func makeNSView(context: Context) -> Probe {
        Probe()
    }

    func updateNSView(_ probe: Probe, context: Context) {}

    final class Probe: NSView {
        private var reopened = false

        deinit {
            NotificationCenter.default.removeObserver(self)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            clear(window)
            // A closed window keeps its views. Clear again when it opens next time.
            NotificationCenter.default.addObserver(self, selector: #selector(willClose),
                                                   name: NSWindow.willCloseNotification, object: window)
            NotificationCenter.default.addObserver(self, selector: #selector(didBecomeKey),
                                                   name: NSWindow.didBecomeKeyNotification, object: window)
        }

        @objc private func willClose(_ note: Notification) {
            reopened = true
        }

        @objc private func didBecomeKey(_ note: Notification) {
            guard reopened, let window else { return }
            reopened = false
            clear(window)
        }

        /// AppKit picks a first control right after the window shows. Clear it after that, unless the user
        /// clicked directly into an editable text input in this window.
        private func clear(_ window: NSWindow) {
            guard FocusBehavior.shouldClearFocus(for: window, event: NSApp?.currentEvent) else { return }
            DispatchQueue.main.async { [weak window] in
                guard let window, FocusBehavior.shouldClearFocus(for: window, event: NSApp?.currentEvent) else {
                    return
                }
                window.makeFirstResponder(nil)
            }
        }
    }
}

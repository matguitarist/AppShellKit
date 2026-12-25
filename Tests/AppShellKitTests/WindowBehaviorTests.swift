import AppKit
import Foundation
import SwiftUI
import Testing
@testable import AppShellKit

@MainActor
@Suite struct WindowBehaviorTests {
    @Test func fitsContentIgnoresTransientZeroHeight() {
        if #available(macOS 15, *) {
            #expect(FitsContent.nextHeight(current: nil, measured: 0) == nil)
            #expect(FitsContent.nextHeight(current: nil, measured: -12) == nil)
            #expect(FitsContent.nextHeight(current: nil, measured: .nan) == nil)
            #expect(FitsContent.nextHeight(current: nil, measured: 240.2) == 241)
            // Transient empty List/Form collapse must not zero out a measured height.
            #expect(FitsContent.nextHeight(current: 241, measured: 0) == 241)
            #expect(FitsContent.nextHeight(current: 241, measured: -4) == 241)
            // Small sub-point jitter is ignored; real changes apply.
            #expect(FitsContent.nextHeight(current: 241, measured: 240.6) == 241)
            #expect(FitsContent.nextHeight(current: 241, measured: 312) == 312)
        }
    }

    /// The scroll view a page sits in, laid out in a window of the given height.
    private func scrollView(pageHeight: CGFloat, windowHeight: CGFloat) throws -> (host: NSView, scroll: NSScrollView) {
        let host = NSHostingView(rootView: Color.clear.frame(width: 100, height: pageHeight).scrollsWhenTall())
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: windowHeight),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        host.sizingOptions = [.minSize]
        window.contentView = host
        window.setContentSize(NSSize(width: 300, height: windowHeight))
        host.layoutSubtreeIfNeeded()
        func find(_ view: NSView) -> NSScrollView? {
            (view as? NSScrollView) ?? view.subviews.lazy.compactMap(find).first
        }
        return (host, try #require(find(host)))
    }

    @Test func scrollsWhenTallKeepsATallPageOutOfTheWindowsSmallestHeight() throws {
        let plain = NSHostingView(rootView: Color.clear.frame(width: 100, height: 2000))
        #expect(plain.fittingSize.height == 2000)
        let (host, scroll) = try scrollView(pageHeight: 2000, windowHeight: 400)
        #expect(host.fittingSize.height < 400)
        #expect(scroll.frame.height == 400)
        #expect(try #require(scroll.documentView).frame.height == 2000)
    }

    @Test func scrollsWhenTallFillsTheWindowWithAShortPage() throws {
        let (_, scroll) = try scrollView(pageHeight: 120, windowHeight: 400)
        #expect(try #require(scroll.documentView).frame.height == 400)
    }

    @Test func editableTextInputDetectionDistinguishesLabelsFromInputs() {
        let editableField = NSTextField(frame: NSRect(x: 0, y: 0, width: 120, height: 24))
        editableField.isEditable = true
        let childInEditable = NSView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
        editableField.addSubview(childInEditable)

        let label = NSTextField(labelWithString: "Static")
        let editableTextView = NSTextView(frame: NSRect(x: 0, y: 0, width: 100, height: 40))
        editableTextView.isEditable = true
        let readOnlyTextView = NSTextView(frame: NSRect(x: 0, y: 0, width: 100, height: 40))
        readOnlyTextView.isEditable = false

        #expect(FocusBehavior.isEditableTextInput(editableField))
        #expect(FocusBehavior.isEditableTextInput(childInEditable))
        #expect(FocusBehavior.isEditableTextInput(editableTextView))
        #expect(!FocusBehavior.isEditableTextInput(label))
        #expect(!FocusBehavior.isEditableTextInput(readOnlyTextView))
        #expect(!FocusBehavior.isEditableTextInput(NSView()))
        #expect(!FocusBehavior.isEditableTextInput(nil))
    }

    @Test func shouldClearFocusPreservesClickInsideEditableField() throws {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let field = NSTextField(frame: NSRect(x: 20, y: 20, width: 140, height: 24))
        field.isEditable = true
        let label = NSTextField(labelWithString: "Title")
        label.frame = NSRect(x: 20, y: 100, width: 140, height: 20)
        window.contentView?.addSubview(field)
        window.contentView?.addSubview(label)

        #expect(FocusBehavior.shouldClearFocus(for: window, event: nil))

        let clickOnField = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: NSPoint(x: 40, y: 30),
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 1,
            clickCount: 1,
            pressure: 1
        ))
        #expect(!FocusBehavior.shouldClearFocus(for: window, event: clickOnField))

        let clickOnLabel = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: NSPoint(x: 40, y: 110),
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 2,
            clickCount: 1,
            pressure: 1
        ))
        #expect(FocusBehavior.shouldClearFocus(for: window, event: clickOnLabel))
    }
}

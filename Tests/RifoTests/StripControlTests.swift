import AppKit
import Testing

@testable import Rifo

@MainActor
struct StripControlTests {
    @Test func segmentsFollowTabsAndSplits() throws {
        let control = StripControl()
        let first = Window(id: "1", bundleID: "", app: "Ghostty", title: "sh", screenNumber: 1)
        let second = Window(id: "2", bundleID: "", app: "Safari", title: "Docs", screenNumber: 1)
        let third = Window(id: "3", bundleID: "", app: "Notes", title: "Todo", screenNumber: 1)
        let split = try #require(Split(ids: ["2", "3"], isStacked: false))
        let tabs = Tab.group([first, second, third], splits: [split])

        control.show(ScreenTabs(screenNumber: 1, tabs: tabs, selectedID: "3", isFocused: true))
        #expect(control.segmentCount == 2)
        #expect(control.label(forSegment: 0) == "Ghostty")
        #expect(control.label(forSegment: 1) == "Safari │ Notes")
        #expect(control.selectedSegment == 1)

        // Updating with the same count preserves segmentCount and updates selection.
        control.show(ScreenTabs(screenNumber: 1, tabs: tabs, selectedID: "1", isFocused: true))
        #expect(control.segmentCount == 2)
        #expect(control.selectedSegment == 0)

        control.show(ScreenTabs(screenNumber: 1, tabs: tabs, selectedID: nil, isFocused: false))
        #expect(control.selectedSegment == -1)

        control.show(nil)
        #expect(control.segmentCount == 0)
        #expect(control.selectedSegment == -1)
    }

    @Test func anchorPointMapsToTabOrigin() throws {
        let control = StripControl()
        control.frame = NSRect(x: 0, y: 0, width: 300, height: 30)
        let windows = [
            Window(id: "a", bundleID: "", app: "A", title: "A", screenNumber: 1),
            Window(id: "b", bundleID: "", app: "B", title: "B", screenNumber: 1),
            Window(id: "c", bundleID: "", app: "C", title: "C", screenNumber: 1),
            Window(id: "d", bundleID: "", app: "D", title: "D", screenNumber: 1),
        ]
        let split = try #require(Split(ids: ["b", "c"], isStacked: false))
        let tabs = Tab.group(windows, splits: [split])

        control.show(ScreenTabs(screenNumber: 1, tabs: tabs, selectedID: "a", isFocused: true))
        #expect(control.anchorPoint(for: "a")?.x == 0)
        #expect(control.anchorPoint(for: "b")?.x == 100)
        #expect(control.anchorPoint(for: "c")?.x == 100)
        #expect(control.anchorPoint(for: "d")?.x == 200)
        #expect(control.anchorPoint(for: "missing") == nil)
        #expect(control.acceptsFirstMouse(for: nil))
    }

    @Test func anchorPointHandlesEmptyBoundsAndRightToLeft() throws {
        let control = StripControl()
        let windows = [
            Window(id: "a", bundleID: "", app: "A", title: "A", screenNumber: 1),
            Window(id: "b", bundleID: "", app: "B", title: "B", screenNumber: 1),
            Window(id: "c", bundleID: "", app: "C", title: "C", screenNumber: 1),
        ]
        let tabs = Tab.group(windows, splits: [])
        control.show(ScreenTabs(screenNumber: 1, tabs: tabs, selectedID: "a", isFocused: true))

        control.frame = .zero
        #expect(control.anchorPoint(for: "a") == nil)
        control.frame = NSRect(x: 0, y: 0, width: 300, height: 0)
        #expect(control.anchorPoint(for: "a") == nil)

        control.frame = NSRect(x: 0, y: 0, width: 300, height: 30)
        control.userInterfaceLayoutDirection = .rightToLeft
        #expect(control.anchorPoint(for: "a")?.x == 200)
        #expect(control.anchorPoint(for: "b")?.x == 100)
        #expect(control.anchorPoint(for: "c")?.x == 0)
    }

    @Test func clickDispatchesToggleOnlyWhenScreenHoldsFocus() throws {
        let control = StripControl()
        let first = Window(id: "1", bundleID: "", app: "Ghostty", title: "sh", screenNumber: 1)
        let second = Window(id: "2", bundleID: "", app: "Safari", title: "Docs", screenNumber: 1)
        let split = try #require(Split(ids: ["1", "2"], isStacked: false))
        let tabs = Tab.group([first, second], splits: [split])
        var selected: [WindowID] = []
        control.onSelect = { selected.append($0) }

        control.show(
            ScreenTabs(
                screenNumber: 1, tabs: tabs, selectedID: "1", isFocused: true, holdsFocus: true))
        control.selectedSegment = 0
        control.sendAction(control.action, to: control.target)

        // Focused screen while a floating window holds focus must not toggle split halves.
        control.show(
            ScreenTabs(
                screenNumber: 1, tabs: tabs, selectedID: "1", isFocused: true, holdsFocus: false))
        control.selectedSegment = 0
        control.sendAction(control.action, to: control.target)

        control.show(
            ScreenTabs(
                screenNumber: 1, tabs: tabs, selectedID: "1", isFocused: false, holdsFocus: false))
        control.selectedSegment = 0
        control.sendAction(control.action, to: control.target)

        #expect(selected == ["2", "1", "1"])
    }

    @Test func pillMaskIsStretchableWithRadiusCapInsets() {
        let mask = StripPanel.pillMask(radius: 15)
        #expect(mask.size == NSSize(width: 32, height: 30))
        #expect(mask.resizingMode == .stretch)
        #expect(mask.capInsets.left == 15)
        #expect(mask.capInsets.right == 15)
        #expect(mask.capInsets.top == 0)
        #expect(mask.capInsets.bottom == 0)
    }
}

@MainActor
struct AppIconsTests {
    @Test func emptyAndUnknownBundleIDsReturnNil() {
        #expect(AppIcons.icon(for: "", size: 16) == nil)
        #expect(AppIcons.icon(for: "com.rifo.nonexistent.app.test", size: 16) == nil)
        #expect(AppIcons.icon(for: "com.rifo.nonexistent.app.test", size: 16) == nil)
    }

    @Test func distinctSizesKeepIndependentCachedImages() {
        let small = AppIcons.icon(for: "com.apple.finder", size: 16)
        let large = AppIcons.icon(for: "com.apple.finder", size: 24)
        let smallAgain = AppIcons.icon(for: "com.apple.finder", size: 16)
        #expect(small != nil)
        #expect(large != nil)
        #expect(small?.size == NSSize(width: 16, height: 16))
        #expect(large?.size == NSSize(width: 24, height: 24))
        #expect(smallAgain === small)
        #expect(small !== large)
    }

    @Test func nonPositiveOrNonFiniteSizesReturnNil() {
        #expect(AppIcons.icon(for: "com.apple.finder", size: 0) == nil)
        #expect(AppIcons.icon(for: "com.apple.finder", size: -16) == nil)
        #expect(AppIcons.icon(for: "com.apple.finder", size: .nan) == nil)
        #expect(AppIcons.icon(for: "com.apple.finder", size: .infinity) == nil)
    }
}

@MainActor
struct StripContentTests {
    @Test func narrowWidthTruncatesModeLabelWithoutOverflow() throws {
        let control = StripControl()
        let content = StripContent(control: control)
        content.frame = NSRect(x: 0, y: 0, width: 40, height: 30)
        content.showMode("Resize Mode")
        content.layoutSubtreeIfNeeded()

        let label = try #require(content.subviews.compactMap { $0 as? NSTextField }.first)
        #expect(label.lineBreakMode == .byTruncatingTail)
        #expect(label.frame.maxX <= content.bounds.maxX)
        #expect(label.frame.width <= content.bounds.width - StripStyle.modeLabelPadding * 2)
        #expect(control.frame.width == 0)

        content.frame = NSRect(x: 0, y: 0, width: 10, height: 30)
        content.layoutSubtreeIfNeeded()
        #expect(label.frame.width == 0)
    }
}

@MainActor
@Suite(.enabled(if: !NSScreen.screens.isEmpty, "needs a screen"))
struct TabStripTests {
    @Test func presentReturnsFalseWhenTabIsMissing() {
        _ = NSApplication.shared
        let strip = TabStrip()
        let window = Window(id: "1", bundleID: "", app: "Ghostty", title: "sh", screenNumber: 1)
        let screen = ScreenTabs(
            screenNumber: 1, tabs: Tab.group([window], splits: []), selectedID: "1",
            isFocused: true)
        strip.show([screen], mode: nil)
        strip.show([screen], mode: "Resize")
        strip.show([screen], mode: "Resize")
        #expect(!strip.present(NSMenu(), under: "missing"))
    }
}

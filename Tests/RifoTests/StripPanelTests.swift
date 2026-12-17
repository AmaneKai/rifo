import AppKit
import Testing

@testable import Rifo

// Tabs are laid out exactly StripStyle.height below the menu bar, so a bar of any other
// height shows desktop under it or hides behind the windows. AppKit sizes the panel from its
// content only once it lays it out, which is what these tests wait for.
// Skipped, and reported as skipped, on a machine with no screen at all, such as some CI runners;
// GitHub's macOS runners have a virtual display, so it runs there.
@MainActor
@Suite(.enabled(if: !NSScreen.screens.isEmpty, "needs a screen"))
struct StripPanelTests {
    @Test func barKeepsItsHeightOnEveryScreen() {
        _ = NSApplication.shared
        for screen in NSScreen.screens {
            let panel = StripPanel(screen: screen)
            panel.control.show(sampleTabs())
            panel.orderFrontRegardless()
            panel.contentView?.layoutSubtreeIfNeeded()
            panel.displayIfNeeded()
            #expect(panel.frame == StripPanel.frame(on: screen), "on \(screen.localizedName)")
            #expect(panel.frame.height == StripStyle.height, "on \(screen.localizedName)")
            panel.orderOut(nil)
        }
    }

    // The mode label must not pull the bar to its own height, as the tabs once did.
    @Test func barKeepsItsHeightWithTheModeLabel() {
        _ = NSApplication.shared
        for screen in NSScreen.screens {
            let panel = StripPanel(screen: screen)
            panel.show(sampleTabs(), mode: "Resize")
            panel.orderFrontRegardless()
            panel.contentView?.layoutSubtreeIfNeeded()
            panel.displayIfNeeded()
            #expect(panel.frame.height == StripStyle.height, "on \(screen.localizedName)")
            #expect(panel.control.frame.width < panel.frame.width - StripStyle.margin.width * 2)
            panel.orderOut(nil)
        }
    }

    @Test func barSitsRightUnderTheMenuBar() {
        for screen in NSScreen.screens {
            let frame = StripPanel.frame(on: screen)
            #expect(frame.maxY == screen.visibleFrame.maxY)
            #expect(frame.width == screen.visibleFrame.width)
        }
    }

    @Test func emptyBarHidesCapsuleAndIgnoresMouseEvents() {
        _ = NSApplication.shared
        guard let screen = NSScreen.screens.first else { return }
        let panel = StripPanel(screen: screen)
        let empty = ScreenTabs(screenNumber: 1, tabs: [], selectedID: nil, isFocused: true)

        panel.show(nil, mode: nil)
        #expect(panel.capsule.isHidden)
        #expect(panel.ignoresMouseEvents)

        panel.show(empty, mode: nil)
        #expect(panel.capsule.isHidden)
        #expect(panel.ignoresMouseEvents)

        panel.show(sampleTabs(), mode: nil)
        #expect(!panel.capsule.isHidden)
        #expect(!panel.ignoresMouseEvents)

        panel.show(nil, mode: "Resize")
        #expect(!panel.capsule.isHidden)
        #expect(!panel.ignoresMouseEvents)
        #expect(panel.alphaValue == 1)
        panel.orderOut(nil)
    }

    @Test func alphaReflectsFocusAndMode() {
        _ = NSApplication.shared
        guard let screen = NSScreen.screens.first else { return }
        let panel = StripPanel(screen: screen)

        panel.show(sampleTabs(isFocused: false), mode: nil)
        #expect(abs(panel.alphaValue - StripStyle.unfocusedAlpha) < 0.001)

        panel.show(sampleTabs(isFocused: true), mode: nil)
        #expect(panel.alphaValue == 1)

        panel.show(sampleTabs(isFocused: false), mode: "Resize")
        #expect(panel.alphaValue == 1)
        panel.orderOut(nil)
    }

    @Test func clearingModeRestoresControlWidth() {
        _ = NSApplication.shared
        guard let screen = NSScreen.screens.first else { return }
        let panel = StripPanel(screen: screen)
        let capsuleWidth = panel.frame.width - StripStyle.margin.width * 2

        panel.show(sampleTabs(), mode: "Resize")
        panel.orderFrontRegardless()
        panel.contentView?.layoutSubtreeIfNeeded()
        #expect(panel.control.frame.width < capsuleWidth)

        panel.show(sampleTabs(), mode: nil)
        panel.contentView?.layoutSubtreeIfNeeded()
        #expect(panel.control.frame.width == capsuleWidth)
        panel.orderOut(nil)
    }

    @Test func collectionBehaviorFollowsDesktopSpacesOnly() {
        _ = NSApplication.shared
        guard let screen = NSScreen.screens.first else { return }
        let panel = StripPanel(screen: screen)
        #expect(panel.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(panel.collectionBehavior.contains(.stationary))
        #expect(panel.collectionBehavior.contains(.ignoresCycle))
        #expect(!panel.collectionBehavior.contains(.fullScreenAuxiliary))
    }

    @Test func degenerateFramesClampToNonNegativeBounds() {
        let tinyVisible = NSRect(x: 10, y: 20, width: 8, height: 4)
        #expect(StripPanel.frame(forVisibleFrame: tinyVisible) == tinyVisible)
        #expect(StripPanel.frame(forVisibleFrame: .zero) == .zero)

        let tinyCapsule = StripPanel.capsuleFrame(in: NSRect(x: 0, y: 0, width: 4, height: 2))
        #expect(tinyCapsule.width == 0 && tinyCapsule.height == 0)
        #expect(tinyCapsule.origin.x.isFinite && tinyCapsule.origin.y.isFinite)

        let zeroCapsule = StripPanel.capsuleFrame(in: .zero)
        #expect(zeroCapsule == .zero)
    }

    private func sampleTabs(isFocused: Bool = true) -> ScreenTabs {
        let windows = ["Ghostty", "Brave Browser", "Discord"].enumerated().map { index, app in
            Window(id: String(index), bundleID: "", app: app, title: app, screenNumber: 1)
        }
        return ScreenTabs(
            screenNumber: 1, tabs: Tab.group(windows, splits: []), selectedID: "0",
            isFocused: isFocused)
    }
}

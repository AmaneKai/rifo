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

    private func sampleTabs() -> ScreenTabs {
        let windows = ["Ghostty", "Brave Browser", "Discord"].enumerated().map { index, app in
            Window(id: String(index), bundleID: "", app: app, title: app, screenNumber: 1)
        }
        return ScreenTabs(
            screenNumber: 1, tabs: Tab.group(windows, splits: []), selectedID: "0", isFocused: true)
    }
}

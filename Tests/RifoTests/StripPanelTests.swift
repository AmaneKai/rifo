import AppKit
import Testing

@testable import Rifo

// AeroSpace leaves exactly StripStyle.height above the windows, so a bar of any other height
// shows desktop under it or hides behind the windows. AppKit sizes the panel from its content
// only once it lays it out, which is what these tests wait for.
@MainActor
struct StripPanelTests {
    @Test func barKeepsItsHeightOnEveryScreen() {
        _ = NSApplication.shared
        #expect(!NSScreen.screens.isEmpty)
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

    @Test func barSitsRightUnderTheMenuBar() {
        for screen in NSScreen.screens {
            let frame = StripPanel.frame(on: screen)
            #expect(frame.maxY == screen.visibleFrame.maxY)
            #expect(frame.width == screen.visibleFrame.width)
        }
    }

    private func sampleTabs() -> ScreenTabs {
        let windows = ["Ghostty", "Brave Browser", "Discord"].enumerated().map { index, app in
            Window(
                id: String(index), layout: .hAccordion, workspaceIsFocused: true,
                workspaceIsVisible: true, screenNumber: 1, isFullscreen: false, bundleID: "",
                app: app, title: app)
        }
        return ScreenTabs(
            screenNumber: 1, tabs: Tab.group(windows), selectedID: "0", isFocused: true)
    }
}

import Foundation

// Listens to AeroSpace's `subscribe` stream so rifo notices every change without hooks in
// aerospace.toml. The stream runs on its own thread and its own connection, and is reopened
// whenever it ends, for example when AeroSpace restarts.
final class AeroSpaceEvents {
    // What one event says about focus. focus-changed names the newly focused window, so the
    // refresh that follows need not ask AeroSpace for it.
    enum FocusReport {
        case unchanged
        case changed(WindowID?)
    }

    private struct Frame: Decodable {
        let event: String
        // Absent when focus lands on an empty workspace.
        let windowId: Int?

        enum CodingKeys: String, CodingKey {
            case event = "_event"
            case windowId
        }
    }

    private static let focusChanged = "focus-changed"
    private static let events = [
        focusChanged, "focused-monitor-changed", "focused-workspace-changed",
        "window-detected", "binding-triggered",
    ]
    private static let restartDelay: TimeInterval = 2

    private let onEvent: (FocusReport) -> Void

    init(onEvent: @escaping (FocusReport) -> Void) {
        self.onEvent = onEvent
    }

    func start() {
        let thread = Thread { [onEvent] in Self.listen(onEvent: onEvent) }
        thread.name = "dev.rifo.aerospace-events"
        thread.start()
    }

    private static func listen(onEvent: @escaping (FocusReport) -> Void) {
        let arguments = ["subscribe", "--no-send-initial"] + events
        while true {
            AeroSpaceSocket(receiveTimeout: nil).stream(arguments) { data in
                // Frames that are not events carry nothing to act on.
                guard let frame = try? JSONDecoder().decode(Frame.self, from: data) else { return }
                let focus = frame.windowId.map(String.init)
                onEvent(frame.event == focusChanged ? .changed(focus) : .unchanged)
            }
            Thread.sleep(forTimeInterval: restartDelay)
        }
    }
}

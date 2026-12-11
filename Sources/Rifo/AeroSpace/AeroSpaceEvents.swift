import Foundation

// Listens to AeroSpace's `subscribe` stream so rifo notices every change without hooks in
// aerospace.toml. The stream runs on its own thread and its own connection, and is reopened
// whenever it ends, for example when AeroSpace restarts.
final class AeroSpaceEvents {
    private static let events = [
        "focus-changed", "focused-monitor-changed", "focused-workspace-changed",
        "window-detected", "binding-triggered",
    ]
    private static let restartDelay: TimeInterval = 2

    private let onEvent: () -> Void

    init(onEvent: @escaping () -> Void) {
        self.onEvent = onEvent
    }

    func start() {
        let thread = Thread { [onEvent] in Self.listen(onEvent: onEvent) }
        thread.name = "dev.rifo.aerospace-events"
        thread.start()
    }

    private static func listen(onEvent: @escaping () -> Void) {
        let arguments = ["subscribe", "--no-send-initial"] + events
        while true {
            AeroSpaceSocket(receiveTimeout: nil).stream(arguments) { _ in onEvent() }
            Thread.sleep(forTimeInterval: restartDelay)
        }
    }
}

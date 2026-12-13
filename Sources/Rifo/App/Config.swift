import Foundation

enum Config {
    static let notificationPrefix = "dev.rifo."
    static let lockPath = NSHomeDirectory() + "/.cache/rifo.lock"
    static let lockFileMode: mode_t = 0o644
    static let logPath = NSHomeDirectory() + "/Library/Logs/rifo.log"
    static let logFileMode: mode_t = 0o644
    static let verboseLogKey = "verboseLog"
    static let sessionPath = NSHomeDirectory() + "/.cache/rifo.running"
    static let statePath = NSHomeDirectory() + "/Library/Application Support/Rifo/state.json"
    // How long remembered windows keep their places while their apps are still being found.
    static let restoreGrace: TimeInterval = 10
    // One display frame: long enough to fold the burst of events one key press causes into a
    // single redraw, short enough that the bar still updates on the next frame.
    static let refreshDelay: TimeInterval = 1.0 / 60
    // A new window is often not on screen yet when its app reports it, so it is looked at
    // again a moment later.
    static let newWindowDelay: TimeInterval = 0.3
    // How long a window rifo focused counts as focused before macOS confirms it.
    static let focusSettleTime: TimeInterval = 0.5
    static let maxSubtitleLength = 48
    static let pickerIconSize: CGFloat = 20
    static let pickerShortcutCount = 9

    // Apps whose windows never become tabs, by bundle id: workflows that need overlapping,
    // freely sized windows.
    static let floatingApps: Set<String> = [
        "com.apple.garageband10",
        "com.image-line.flstudio",
    ]
    // A window taken out of the tabs shrinks to this share of the screen, so it visibly floats.
    static let floatScale: CGFloat = 0.7
    // How far one press in resize mode moves a split's divider or a floating window's edge.
    static let resizeStep: CGFloat = 50
    static let resizeModeLabel = "Resize"
    // Resize mode ends by itself after this long without one of its keys.
    static let resizeModeTimeout: TimeInterval = 8
    static let appleScriptRunner = "/usr/bin/osascript"
    // ⌥Enter: a new window in the running Ghostty, starting it when it is not running.
    static let newTerminalScript = [
        "if application \"Ghostty\" is running then tell application \"Ghostty\" to new window",
        "tell application \"Ghostty\" to activate",
    ]
}

import Foundation

// Constants rifo itself needs. What a person may want to change is in Settings.
enum Config {
    static let settingsPath = NSHomeDirectory() + "/.config/rifo/config"
    static let lockPath = NSHomeDirectory() + "/.cache/rifo.lock"
    static let lockFileMode: mode_t = 0o600
    static let logPath = NSHomeDirectory() + "/Library/Logs/rifo.log"
    static let logFileMode: mode_t = 0o600
    static let verboseLogKey = "verboseLog"
    static let sessionPath = NSHomeDirectory() + "/.cache/rifo.running"
    static let statePath = NSHomeDirectory() + "/Library/Application Support/Rifo/state.json"
    static let socketPath = NSHomeDirectory() + "/Library/Application Support/Rifo/rifo.sock"
    // Far more than either file ever holds; anything larger is not one rifo should parse.
    static let maxSettingsSize = 64 * 1024
    static let maxStateSize = 1024 * 1024
    // Kept while a moved floating window catches up: longer than Placement's every attempt.
    static let displayHintTime: TimeInterval = 1.5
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
    // How long an app has to say whether its new window can be resized.
    static let sizeAnswerTime: TimeInterval = 5
    static let maxSubtitleLength = 48
    static let pickerIconSize: CGFloat = 20
    static let pickerShortcutCount = 9

    static let resizeModeLabel = "Resize"
}

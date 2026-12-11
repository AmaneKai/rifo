import Foundation

enum Config {
    static let notificationPrefix = "dev.rifo."
    static let lockPath = NSHomeDirectory() + "/.cache/rifo.lock"
    static let lockFileMode: mode_t = 0o644
    static let maxNameLength = 16
    static let maxSubtitleLength = 48
    static let maxItems = 10
    static let pickerIconSize: CGFloat = 20
    static let pickerShortcutCount = 9
    static let splitTitleSeparator = " │ "
}

import Foundation

// Everything a person may want different, with defaults that work on any Mac. The config file
// (SettingsFile) changes them.
struct Settings: Equatable {
    // Program and arguments run for "new-terminal"; a leading ~ is the home folder. Opening a
    // folder with Terminal, which every Mac has, gives a new window without any permission.
    var terminal = ["open", "-a", "Terminal", "~"]
    // Bundle ids of apps whose windows never become tabs: work that needs overlapping,
    // freely sized windows.
    var floatingApps: Set<String> = ["com.apple.garageband10", "com.image-line.flstudio"]
    // A window taken out of the tabs shrinks to this share of the screen, so it visibly floats.
    var floatScale: Double = 0.7
    // How far one press in resize mode moves a split's divider or a floating window's edge.
    var resizeStep: Double = 50
    // Resize mode ends by itself after this long without one of its keys.
    var resizeModeTimeout: TimeInterval = 8
    var keys = Settings.chords(defaultKeys)
    // Held only while resize mode is on, since they take plain letters from every app.
    var resizeKeys = Settings.chords(defaultResizeKeys)

    // i3's keys, as rifo's users know them. docs/keymap.md also describes an ergonomic set.
    private static let defaultKeys: [String: Command] = [
        "alt-h": .prev, "alt-l": .next, "alt-shift-h": .movePrev, "alt-shift-l": .moveNext,
        "alt-tab": .recent,
        "alt-shift-b": .splitSideBySide, "alt-shift-v": .splitStacked,
        "alt-enter": .newTerminal, "alt-q": .close,
        "alt-shift-space": .toggleFloat, "alt-m": .toggleZoom,
        "alt-comma": .screenPrev, "alt-period": .screenNext,
        "alt-shift-comma": .moveToScreenPrev, "alt-shift-period": .moveToScreenNext,
        "alt-r": .resize, "alt-shift-c": .reloadConfig,
        "alt-minus": .scratchpad, "alt-shift-minus": .moveToScratchpad,
        "alt-1": .tab1, "alt-2": .tab2, "alt-3": .tab3, "alt-4": .tab4, "alt-5": .tab5,
        "alt-6": .tab6, "alt-7": .tab7, "alt-8": .tab8, "alt-9": .tab9,
    ]

    private static let defaultResizeKeys: [String: Command] = [
        "h": .resizeNarrower, "j": .resizeTaller, "k": .resizeShorter, "l": .resizeWider,
        "enter": .resizeDone, "esc": .resizeDone,
    ]

    private static func chords(_ named: [String: Command]) -> [KeyChord: Command] {
        Dictionary(
            named.compactMap { name, command in KeyChord(name).map { ($0, command) } },
            uniquingKeysWith: { first, _ in first })
    }
}

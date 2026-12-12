// CoreGraphics window numbers, as text. The Accessibility API and the window server agree on
// them, so a window found through one can be matched in the other.
typealias WindowID = String

// What a tab shows about one window.
struct Window: Equatable {
    let id: WindowID
    let bundleID: String
    let app: String
    let title: String
    // 1-based index into NSScreen.screens.
    let screenNumber: Int
}

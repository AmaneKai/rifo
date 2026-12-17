import AppKit

// A system segmented control, one segment per tab, so the strip is drawn by AppKit itself
// and follows the current macOS look, appearance and accent colour.
final class StripControl: NSSegmentedControl {
    var onSelect: ((WindowID) -> Void)?
    private var tabs: [Tab] = []
    private var selectedID: WindowID?
    private var holdsFocus = false

    init() {
        super.init(frame: .zero)
        segmentStyle = .automatic
        segmentDistribution = .fillEqually
        trackingMode = .selectOne
        controlSize = .large
        // Inside a glass view the control is laid out with constraints, and hugging its own
        // 28 pt height would shrink the whole panel below StripStyle.height, leaving a band of
        // desktop between the tab bar and the windows under it.
        setContentHuggingPriority(.defaultLow, for: .vertical)
        target = self
        action = #selector(segmentClicked)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("StripControl is never loaded from a nib")
    }

    // The strip never becomes key, so every click is a first click and must still count.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func show(_ content: ScreenTabs?) {
        tabs = content?.tabs ?? []
        selectedID = content?.selectedID
        holdsFocus = content.map { $0.isFocused && $0.holdsFocus } ?? false
        if segmentCount != tabs.count { segmentCount = tabs.count }
        for (index, tab) in tabs.enumerated() {
            setLabel(tab.title, forSegment: index)
            let shown = tab.shownMember(selectedID: selectedID)
            setImage(
                shown.flatMap { AppIcons.icon(for: $0.bundleID, size: StripStyle.iconSize) },
                forSegment: index)
            setImageScaling(.scaleProportionallyDown, forSegment: index)
        }
        selectedSegment = tabs.firstIndex { tab in selectedID.map(tab.contains) ?? false } ?? -1
    }

    // Lower-left corner of the tab holding the window, in this control's coordinates.
    func anchorPoint(for id: WindowID) -> NSPoint? {
        guard bounds.width > 0, bounds.height > 0,
            let index = tabs.firstIndex(where: { $0.contains(id) })
        else { return nil }
        let tabWidth = bounds.width / CGFloat(tabs.count)
        let visualIndex =
            userInterfaceLayoutDirection == .rightToLeft ? tabs.count - 1 - index : index
        return NSPoint(
            x: bounds.minX + CGFloat(visualIndex) * tabWidth,
            y: isFlipped ? bounds.maxY : bounds.minY)
    }

    @objc private func segmentClicked() {
        guard tabs.indices.contains(selectedSegment),
            let target = tabs[selectedSegment].clickTarget(
                selectedID: selectedID, isFocused: holdsFocus)
        else { return }
        onSelect?(target)
    }
}

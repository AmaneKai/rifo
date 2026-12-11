import AppKit

// A system segmented control, one segment per tab, so the strip is drawn by AppKit itself
// and follows the current macOS look, appearance and accent colour.
final class StripControl: NSSegmentedControl {
    var onSelect: ((WindowID) -> Void)?
    private var tabs: [Tab] = []
    private var selectedID: WindowID?

    init() {
        super.init(frame: .zero)
        segmentStyle = .automatic
        segmentDistribution = .fillEqually
        trackingMode = .selectOne
        controlSize = .large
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
        segmentCount = tabs.count
        for (index, tab) in tabs.enumerated() {
            setLabel(
                tab.members.map(\.app).joined(separator: StripStyle.splitSeparator),
                forSegment: index)
            setImage(icon(for: shownMember(of: tab)), forSegment: index)
            setImageScaling(.scaleProportionallyDown, forSegment: index)
        }
        selectedSegment = tabs.firstIndex { tab in selectedID.map(tab.contains) ?? false } ?? -1
    }

    // Lower-left corner of the tab holding the window, in this control's coordinates.
    func anchorPoint(for id: WindowID) -> NSPoint? {
        guard let index = tabs.firstIndex(where: { $0.contains(id) }) else { return nil }
        let tabWidth = bounds.width / CGFloat(tabs.count)
        return NSPoint(x: CGFloat(index) * tabWidth, y: isFlipped ? bounds.maxY : bounds.minY)
    }

    // Clicking the tab of a split that is already showing switches to its other half.
    @objc private func segmentClicked() {
        guard tabs.indices.contains(selectedSegment) else { return }
        let tab = tabs[selectedSegment]
        let showing = selectedID.flatMap { id in tab.contains(id) ? id : nil }
        let target =
            showing.flatMap { id in tab.sibling(of: id, offset: 1) } ?? tab.members.first?.id
        guard let target else { return }
        onSelect?(target)
    }

    private func shownMember(of tab: Tab) -> Window? {
        tab.members.first { $0.id == selectedID } ?? tab.members.first
    }

    private func icon(for window: Window?) -> NSImage? {
        guard let window, let icon = AppIcons.icon(for: window.bundleID)?.copy() as? NSImage
        else { return nil }
        icon.size = NSSize(width: StripStyle.iconSize, height: StripStyle.iconSize)
        return icon
    }
}

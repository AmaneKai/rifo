import AppKit

extension TabBar {
    func render() {
        let tabs = visibleTabs()
        let focusedID = focused
        DispatchQueue.main.async { self.draw(tabs, focusedID: focusedID) }
    }

    // macOS places each new status item to the left of all existing ones, including system
    // indicators such as the microphone dot. Rebuilding the whole set whenever the count
    // changes keeps the tabs contiguous instead of splitting them around older items.
    // Hidden spare items are avoided because they would still reserve menu bar spacing.
    private func resize(to count: Int) {
        guard statusItems.count != count else { return }
        statusItems.forEach { NSStatusBar.system.removeStatusItem($0) }
        statusItems = (0..<count).map { _ in makeItem() }.reversed()
    }

    private func makeItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(clicked(_:))
        return item
    }

    private func draw(_ tabs: [Tab], focusedID: WindowID?) {
        let shown = Array(tabs.prefix(Config.maxItems))
        shownTargets = shown.compactMap { $0.entryID(movingBy: 1) }
        focusedItemIndex = focusedID.flatMap { id in shown.firstIndex { $0.contains(id) } }
        resize(to: shown.count)
        for (index, (item, tab)) in zip(statusItems, shown).enumerated() {
            guard let button = item.button else { continue }
            button.tag = index
            button.title = tab.title
            button.highlight(index == focusedItemIndex)
        }
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        guard shownTargets.indices.contains(sender.tag) else { return }
        let id = shownTargets[sender.tag]
        queue.async {
            AeroSpace.focus(id)
            self.reload()
            self.render()
        }
    }
}

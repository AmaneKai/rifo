import AppKit

extension TabController {
    func openSplitPicker(_ command: Command) {
        guard let layout = command.splitLayout else { return }
        reload()
        let tiled = visibleWindows().filter { $0.layout != .floating }
        guard let anchorID = focused, tiled.contains(where: { $0.id == anchorID }) else { return }
        let entries = tiled.filter { $0.id != anchorID }
        guard !entries.isEmpty else { return }
        let heading = layout.isStacked ? "Split Stacked With" : "Split Side by Side With"
        DispatchQueue.main.async {
            self.showPicker(heading, entries, anchorID: anchorID, layout: layout)
        }
    }

    private func showPicker(
        _ heading: String, _ entries: [Window], anchorID: WindowID,
        layout: WindowLayout
    ) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(NSMenuItem.sectionHeader(title: heading))
        for (position, entry) in entries.enumerated() {
            let choice = SplitChoice(anchorID: anchorID, partnerID: entry.id, layout: layout)
            menu.addItem(pickerItem(entry, position: position, choice: choice))
        }
        present(menu, under: anchorID)
    }

    private func pickerItem(
        _ entry: Window, position: Int,
        choice: SplitChoice
    ) -> NSMenuItem {
        let shortcut = position < Config.pickerShortcutCount ? String(position + 1) : ""
        let item = NSMenuItem(
            title: entry.app, action: #selector(pickedSplit(_:)),
            keyEquivalent: shortcut)
        item.keyEquivalentModifierMask = []
        item.target = self
        item.representedObject = choice
        let icon = AppIcons.icon(for: entry.bundleID)?.copy() as? NSImage
        icon?.size = NSSize(width: Config.pickerIconSize, height: Config.pickerIconSize)
        item.image = icon
        let showsTitle = !entry.title.isEmpty && entry.title != entry.app
        if #available(macOS 14.4, *), showsTitle {
            item.subtitle = entry.title.truncated(to: Config.maxSubtitleLength)
        }
        return item
    }

    // Dropping the menu from the focused window's own tab keeps it next to what it acts on;
    // the cursor is only a fallback when that tab is not shown.
    private func present(_ menu: NSMenu, under anchorID: WindowID) {
        if !strip.present(menu, under: anchorID) {
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
    }

    @objc private func pickedSplit(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? SplitChoice else { return }
        queue.async {
            self.split(choice)
            self.render()
        }
    }
}

import AppKit

struct PickerEntry {
    let window: Window
    let title: String
}

extension TabBar: NSMenuDelegate {
    func openSplitPicker(_ command: Command) {
        guard let layout = command.splitLayout else { return }
        reload()
        let tiled = visibleWindows().filter { $0.layout != .floating }
        guard let anchorID = focused, tiled.contains(where: { $0.id == anchorID }) else { return }
        let titles = AeroSpace.focusedWorkspaceTitles()
        let entries = tiled.filter { $0.id != anchorID }
            .map { PickerEntry(window: $0, title: titles[$0.id] ?? "") }
        guard !entries.isEmpty else { return }
        let heading = layout.isStacked ? "Split Stacked With" : "Split Side by Side With"
        DispatchQueue.main.async {
            self.showPicker(heading, entries, anchorID: anchorID, layout: layout)
        }
    }

    private func showPicker(
        _ heading: String, _ entries: [PickerEntry], anchorID: WindowID,
        layout: WindowLayout
    ) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        menu.addItem(NSMenuItem.sectionHeader(title: heading))
        for (position, entry) in entries.enumerated() {
            let choice = SplitChoice(anchorID: anchorID, partnerID: entry.window.id, layout: layout)
            menu.addItem(pickerItem(entry, position: position, choice: choice))
        }
        present(menu)
    }

    private func pickerItem(
        _ entry: PickerEntry, position: Int,
        choice: SplitChoice
    ) -> NSMenuItem {
        let shortcut = position < Config.pickerShortcutCount ? String(position + 1) : ""
        let item = NSMenuItem(
            title: entry.window.app, action: #selector(pickedSplit(_:)),
            keyEquivalent: shortcut)
        item.keyEquivalentModifierMask = []
        item.target = self
        item.representedObject = choice
        item.image = appIcon(entry.window.bundleID)
        let showsTitle = !entry.title.isEmpty && entry.title != entry.window.app
        if #available(macOS 14.4, *), showsTitle {
            item.subtitle = entry.title.truncated(to: Config.maxSubtitleLength)
        }
        return item
    }

    private func appIcon(_ bundleID: String) -> NSImage? {
        let workspace = NSWorkspace.shared
        guard let url = workspace.urlForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        let icon = workspace.icon(forFile: url.path)
        icon.size = NSSize(width: Config.pickerIconSize, height: Config.pickerIconSize)
        return icon
    }

    // Opening the menu from the focused tab's own status item makes it drop down exactly like
    // any other menu bar menu; the cursor is only a fallback when no tab is shown.
    private func present(_ menu: NSMenu) {
        guard let index = focusedItemIndex, statusItems.indices.contains(index),
            let button = statusItems[index].button
        else {
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
            return
        }
        statusItems[index].menu = menu
        button.performClick(nil)
    }

    // A status item with a menu ignores its click action, so the menu is detached on close.
    func menuDidClose(_ menu: NSMenu) {
        statusItems.forEach { $0.menu = nil }
    }

    @objc private func pickedSplit(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? SplitChoice else { return }
        queue.async {
            self.split(choice)
            self.render()
        }
    }
}

import AppKit

extension TabController {
    func openSplitPicker(isStacked: Bool) {
        guard !pickerPending else { return }
        let tabbed = tabWindows(on: focusedDisplay)
        guard let anchorID = focused, tabbed.contains(where: { $0.id == anchorID }) else { return }
        let entries = tabbed.filter { $0.id != anchorID }
        guard !entries.isEmpty else { return }
        setResizeMode(false)
        pickerPending = true
        let heading = isStacked ? "Split Stacked With" : "Split Side by Side With"
        // After the key press finishes: a menu tracks the mouse in a loop of its own.
        DispatchQueue.main.async { [weak self] in
            self?.showPicker(heading, anchorID: anchorID, isStacked: isStacked)
        }
    }

    private func showPicker(_ heading: String, anchorID: WindowID, isStacked: Bool) {
        defer { pickerPending = false }
        guard isTabbed(anchorID) else { return }
        let tabbed = tabWindows(on: model.screen(of: anchorID) ?? focusedDisplay)
        guard tabbed.contains(where: { $0.id == anchorID }) else { return }
        let entries = tabbed.filter { $0.id != anchorID }
        guard !entries.isEmpty else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(NSMenuItem.sectionHeader(title: heading))
        for (position, entry) in entries.enumerated() {
            let choice = SplitChoice(
                anchorID: anchorID, partnerID: entry.id, isStacked: isStacked)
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
        item.image = AppIcons.icon(for: entry.bundleID, size: Config.pickerIconSize)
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
        split(choice)
    }
}

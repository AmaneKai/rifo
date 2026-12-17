import CoreGraphics

// What rifo has decided about windows: the tab order, splits, which windows float, fill their
// screen or wait in the scratchpad, and each tab's screen. A plain value with no windows in
// it, so every rule lives here, is tested without apps, and is what rifo saves.
//
// Invariants, kept by every method: a window in a split is not floating and is in no other
// split; a window in the scratchpad floats; saved frames belong to filled floating windows.
struct TabModel: Equatable {
    // What pressing a split key on a window did.
    enum SplitKeyResult: Equatable {
        case notInSplit, undone, turned
    }

    private(set) var order = TabOrder()
    private(set) var splits: [Split] = []
    private(set) var floating: Set<WindowID> = []
    // ⌥M: windows filling their screen's tab area, over everything else there.
    private(set) var filled: Set<WindowID> = []
    // Where a floating window was before ⌥M filled the screen with it.
    private(set) var framesBeforeFill: [WindowID: CGRect] = [:]
    // Minimised until ⌥- shows one, the next to show first.
    private(set) var scratchpad: [WindowID] = []
    private(set) var screens: [WindowID: CGDirectDisplayID] = [:]

    var windowIDs: Set<WindowID> {
        var ids = Set(order.ids)
        ids.formUnion(splits.flatMap(\.ids))
        ids.formUnion(floating)
        ids.formUnion(filled)
        ids.formUnion(scratchpad)
        ids.formUnion(screens.keys)
        return ids
    }

    func isFloating(_ id: WindowID) -> Bool { floating.contains(id) }

    func isFilled(_ id: WindowID) -> Bool { filled.contains(id) }

    func split(containing id: WindowID) -> Split? {
        splits.first { $0.contains(id) }
    }

    func screen(of id: WindowID) -> CGDirectDisplayID? { screens[id] }

    // MARK: Windows coming and going

    mutating func adopt(_ id: WindowID, floats: Bool) {
        guard floats else { return }
        floating.insert(id)
    }

    mutating func forget(_ id: WindowID) {
        forgetAll { $0 == id }
    }

    // Everything about windows not in `live` goes, such as remembered windows that never
    // came back after a restart. Sets rather than closures, here and below: a closure reading
    // the owner of this model while it changes would be an exclusivity violation, which
    // crashes.
    mutating func keepOnly(_ live: Set<WindowID>) {
        forgetAll { !live.contains($0) }
    }

    // `tabbed` in the order new ones should take; see TabOrder.sync.
    mutating func syncOrder(with tabbed: [WindowID], insertingAfter anchor: WindowID?) {
        order.sync(with: tabbed, insertingAfter: anchor)
    }

    // Splits with a half not in `usable`, such as a closed window, are undone.
    mutating func undoSplits(keeping usable: Set<WindowID>) {
        splits.removeAll { !$0.ids.allSatisfy(usable.contains) }
    }

    // MARK: Screens and order

    mutating func place(_ id: WindowID, on display: CGDirectDisplayID?) {
        screens[id] = display
    }

    // A whole tab moves: both halves of a split go together.
    mutating func moveTab(of id: WindowID, to display: CGDirectDisplayID) {
        for member in split(containing: id)?.ids ?? [id] { screens[member] = display }
    }

    mutating func moveTab(_ ids: [WindowID], past target: [WindowID], forward: Bool) {
        order.move(ids, past: target, forward: forward)
    }

    // MARK: Floating and filling

    // Out of the tabs: any split it was in is undone, and it no longer fills the screen.
    mutating func float(_ id: WindowID) {
        floating.insert(id)
        filled.remove(id)
        framesBeforeFill[id] = nil
        splits.removeAll { $0.contains(id) }
        order.removeAll { $0 == id }
        screens.removeValue(forKey: id)
    }

    // Back into the tabs, after `anchor`, on `display`: out of the scratchpad too.
    mutating func sink(_ id: WindowID, after anchor: WindowID?, on display: CGDirectDisplayID?) {
        guard floating.remove(id) != nil else { return }
        filled.remove(id)
        framesBeforeFill[id] = nil
        scratchpad.removeAll { $0 == id }
        order.insert(id, after: anchor)
        screens[id] = display
    }

    // `frame` is where a floating window is now, to go back to; tabs need none.
    mutating func fill(_ id: WindowID, returningTo frame: CGRect?) {
        guard filled.insert(id).inserted, floating.contains(id), let frame else { return }
        framesBeforeFill[id] = frame
    }

    // For a filled floating window that changed screens: where it goes back to from now on.
    mutating func moveReturnFrame(of id: WindowID, to frame: CGRect) {
        guard filled.contains(id), floating.contains(id) else { return }
        framesBeforeFill[id] = frame
    }

    // Where a floating window goes back to, if anywhere.
    mutating func unfill(_ id: WindowID) -> CGRect? {
        guard filled.remove(id) != nil else { return nil }
        return framesBeforeFill.removeValue(forKey: id)
    }

    // MARK: Splits

    // The partner leaves any split it was in, and its tab moves right after the anchor's, on
    // the anchor's screen. False when either floats or they are the same window.
    mutating func split(_ anchor: WindowID, with partner: WindowID, isStacked: Bool) -> Bool {
        let ids = [anchor, partner]
        guard !ids.contains(where: floating.contains),
            let split = Split(ids: ids, isStacked: isStacked)
        else { return false }
        splits.removeAll { existing in ids.contains(where: existing.contains) }
        splits.append(split)
        filled.subtract(ids)
        if order.ids.contains(anchor) {
            order.move([partner], past: [anchor], forward: true)
        }
        screens[partner] = screens[anchor]
        return true
    }

    // The same orientation undoes the split; the other one turns it.
    mutating func pressSplitKey(on id: WindowID, isStacked: Bool) -> SplitKeyResult {
        guard let index = splits.firstIndex(where: { $0.contains(id) }) else {
            return .notInSplit
        }
        if splits[index].isStacked == isStacked {
            splits.remove(at: index)
            return .undone
        }
        splits[index].isStacked = isStacked
        return .turned
    }

    mutating func swapSplitHalves(containing id: WindowID) {
        guard let index = splits.firstIndex(where: { $0.contains(id) }) else { return }
        splits[index].swapHalves()
    }

    mutating func resizeSplit(containing id: WindowID, by points: CGFloat, in area: CGRect) {
        guard let index = splits.firstIndex(where: { $0.contains(id) }) else { return }
        splits[index].resize(id, by: points, in: area)
    }

    // MARK: Scratchpad

    // Floats it and puts it last in line.
    mutating func sendToScratchpad(_ id: WindowID) {
        float(id)
        scratchpad.removeAll { $0 == id }
        scratchpad.append(id)
    }

    // The window to show next, which then goes to the back of the line, like i3's cycling.
    mutating func takeNextScratchpadWindow() -> WindowID? {
        guard !scratchpad.isEmpty else { return nil }
        let next = scratchpad.removeFirst()
        scratchpad.append(next)
        return next
    }

    private mutating func forgetAll(where isGone: (WindowID) -> Bool) {
        order.removeAll(where: isGone)
        splits.removeAll { $0.ids.contains(where: isGone) }
        floating = floating.filter { !isGone($0) }
        filled = filled.filter { !isGone($0) }
        framesBeforeFill = framesBeforeFill.filter { !isGone($0.key) }
        scratchpad.removeAll(where: isGone)
        screens = screens.filter { !isGone($0.key) }
    }
}

extension TabModel: Codable {
    private enum CodingKeys: String, CodingKey {
        case order, splits, floating, filled, framesBeforeFill, scratchpad, screens
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let order = try container.decode(TabOrder.self, forKey: .order)
        let splits = try container.decode([Split].self, forKey: .splits)
        let floating = try container.decode(Set<WindowID>.self, forKey: .floating)
        let filled = try container.decode(Set<WindowID>.self, forKey: .filled)
        let framesBeforeFill = try container.decode(
            [WindowID: CGRect].self, forKey: .framesBeforeFill)
        let scratchpad = try container.decode([WindowID].self, forKey: .scratchpad)
        let screens = try container.decode([WindowID: CGDirectDisplayID].self, forKey: .screens)
        try Self.validate(
            order: order, splits: splits, floating: floating, filled: filled,
            framesBeforeFill: framesBeforeFill, scratchpad: scratchpad, in: container)
        self.order = order
        self.splits = splits
        self.floating = floating
        self.filled = filled
        self.framesBeforeFill = framesBeforeFill
        self.scratchpad = scratchpad
        self.screens = screens
    }

    private static func validate(
        order: TabOrder,
        splits: [Split],
        floating: Set<WindowID>,
        filled: Set<WindowID>,
        framesBeforeFill: [WindowID: CGRect],
        scratchpad: [WindowID],
        in container: KeyedDecodingContainer<CodingKeys>
    ) throws {
        guard Set(order.ids).isDisjoint(with: floating) else {
            throw DecodingError.dataCorruptedError(
                forKey: .order, in: container, debugDescription: "floating window in order")
        }
        let splitIDs = splits.flatMap(\.ids)
        guard Set(splitIDs).count == splitIDs.count else {
            throw DecodingError.dataCorruptedError(
                forKey: .splits, in: container, debugDescription: "overlapping splits")
        }
        guard floating.isDisjoint(with: splitIDs) else {
            throw DecodingError.dataCorruptedError(
                forKey: .splits, in: container, debugDescription: "floating window in split")
        }
        guard Set(scratchpad).count == scratchpad.count, scratchpad.allSatisfy(floating.contains)
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .scratchpad, in: container, debugDescription: "invalid scratchpad")
        }
        guard framesBeforeFill.keys.allSatisfy({ floating.contains($0) && filled.contains($0) })
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .framesBeforeFill, in: container,
                debugDescription: "invalid saved frame before fill")
        }
    }
}

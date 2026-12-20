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
        splitIndex(containing: id).map { splits[$0] }
    }

    private func splitIndex(containing id: WindowID) -> Int? {
        splits.firstIndex { $0.contains(id) }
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
        order.sync(with: tabbed, insertingAfter: anchor.map(lastOfTab))
    }

    // Splits with a half not in `usable`, such as a closed window, are undone.
    mutating func undoSplits(keeping usable: Set<WindowID>) {
        splits.removeAll { !$0.ids.allSatisfy(usable.contains) }
    }

    // The window of the anchor's tab that comes last in the order: a new tab goes after a
    // split, never between its halves.
    private func lastOfTab(_ anchor: WindowID) -> WindowID {
        guard let members = split(containing: anchor)?.ids else { return anchor }
        return order.ids.last(where: members.contains) ?? anchor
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
        order.insert(id, after: anchor.map(lastOfTab))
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
        guard let index = splitIndex(containing: id) else { return .notInSplit }
        filled.subtract(splits[index].ids)
        if splits[index].isStacked == isStacked {
            splits.remove(at: index)
            return .undone
        }
        splits[index].isStacked = isStacked
        return .turned
    }

    mutating func swapSplitHalves(containing id: WindowID) {
        guard let index = splitIndex(containing: id) else { return }
        splits[index].swapHalves()
        order.swap(splits[index].ids[0], splits[index].ids[1])
        filled.subtract(splits[index].ids)
    }

    // Focus moving to one half of a split ends the other half's zoom, or they would overlap.
    mutating func unfillSiblings(of id: WindowID) {
        for sibling in split(containing: id)?.ids ?? [] where sibling != id {
            filled.remove(sibling)
        }
    }

    mutating func resizeSplit(containing id: WindowID, by points: CGFloat, in area: CGRect) {
        splitIndex(containing: id).map { splits[$0].resize(id, by: points, in: area) }
    }

    // MARK: Scratchpad

    // Floats it and puts it last in line. Returns the frame a filled window had before, which
    // floating forgets and the window should get back.
    @discardableResult
    mutating func sendToScratchpad(_ id: WindowID) -> CGRect? {
        let frameBeforeFill = framesBeforeFill[id]
        float(id)
        scratchpad.removeAll { $0 == id }
        scratchpad.append(id)
        return frameBeforeFill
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

// A damaged or edited state file is refused whole, so no broken invariant gets in.
extension TabModel: Codable {
    private enum CodingKeys: String, CodingKey {
        case order, splits, floating, filled, framesBeforeFill, scratchpad, screens
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        order = try values.decode(TabOrder.self, forKey: .order)
        splits = try values.decode([Split].self, forKey: .splits)
        floating = try values.decode(Set<WindowID>.self, forKey: .floating)
        filled = try values.decode(Set<WindowID>.self, forKey: .filled)
        framesBeforeFill = try values.decode([WindowID: CGRect].self, forKey: .framesBeforeFill)
        scratchpad = try values.decode([WindowID].self, forKey: .scratchpad)
        screens = try values.decode([WindowID: CGDirectDisplayID].self, forKey: .screens)
        guard isConsistent else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: values.codingPath, debugDescription: "broken invariant"))
        }
    }

    private var isConsistent: Bool {
        let members = splits.flatMap(\.ids)
        return Set(members).count == members.count && floating.isDisjoint(with: members)
            && floating.isDisjoint(with: order.ids)
            && Set(scratchpad).count == scratchpad.count && floating.isSuperset(of: scratchpad)
            && framesBeforeFill.keys.allSatisfy { filled.contains($0) && floating.contains($0) }
    }
}

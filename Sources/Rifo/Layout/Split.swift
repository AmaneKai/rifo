import CoreGraphics

// Two windows sharing one tab, side by side or one above the other. Always exactly two
// different windows with a ratio inside the allowed range: the initialiser and the decoder
// refuse anything else, so the layout code can rely on it.
struct Split: Equatable {
    static let evenRatio: CGFloat = 0.5
    // The smallest share either half can be resized to.
    static let minRatio: CGFloat = 0.1
    private static let memberCount = 2

    // Left to right, or top to bottom.
    private(set) var ids: [WindowID]
    var isStacked: Bool
    // The first window's share of the tab.
    private(set) var ratio: CGFloat

    init?(ids: [WindowID], isStacked: Bool, ratio: CGFloat = Split.evenRatio) {
        guard Self.isValid(ids: ids, ratio: ratio) else { return nil }
        self.ids = ids
        self.isStacked = isStacked
        self.ratio = ratio
    }

    func contains(_ id: WindowID) -> Bool {
        ids.contains(id)
    }

    // In CoreGraphics coordinates, where the first half of a stacked split is the top one.
    func frame(of id: WindowID, in area: CGRect) -> CGRect? {
        guard let index = ids.firstIndex(of: id) else { return nil }
        let length = isStacked ? area.height : area.width
        let edge: CGRectEdge = isStacked ? .minYEdge : .minXEdge
        let halves = area.divided(atDistance: (length * ratio).rounded(), from: edge)
        return index == 0 ? halves.slice : halves.remainder
    }

    // Grows `id` by `points` along the split, or shrinks it when negative.
    mutating func resize(_ id: WindowID, by points: CGFloat, in area: CGRect) {
        guard let index = ids.firstIndex(of: id), points.isFinite else { return }
        let length = isStacked ? area.height : area.width
        guard length > 0 else { return }
        let change = points / length * (index == 0 ? 1 : -1)
        ratio = Self.clamped(ratio + change)
    }

    // The halves trade places, each keeping its size.
    mutating func swapHalves() {
        ids.reverse()
        ratio = Self.clamped(1 - ratio)
    }

    private static func clamped(_ ratio: CGFloat) -> CGFloat {
        min(max(ratio, minRatio), 1 - minRatio)
    }

    private static func isValid(ids: [WindowID], ratio: CGFloat) -> Bool {
        ids.count == memberCount && Set(ids).count == memberCount && ratio.isFinite
            && clamped(ratio) == ratio
    }
}

// Decoding runs the same checks as the initialiser, so a damaged state file cannot produce a
// split the layout would mishandle.
extension Split: Codable {
    private enum CodingKeys: String, CodingKey {
        case ids, isStacked, ratio
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let ids = try container.decode([WindowID].self, forKey: .ids)
        let isStacked = try container.decode(Bool.self, forKey: .isStacked)
        let ratio = try container.decode(CGFloat.self, forKey: .ratio)
        guard let split = Split(ids: ids, isStacked: isStacked, ratio: ratio) else {
            throw DecodingError.dataCorruptedError(
                forKey: .ids, in: container, debugDescription: "not two windows in range")
        }
        self = split
    }
}

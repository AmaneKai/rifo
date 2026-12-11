extension String {
    func truncated(to limit: Int) -> String {
        guard limit > 0 else { return "" }
        guard count > limit else { return self }
        return String(prefix(limit - 1)) + "…"
    }
}

extension Array {
    func element(wrapping index: Int) -> Element? {
        guard !isEmpty else { return nil }
        return self[((index % count) + count) % count]
    }
}

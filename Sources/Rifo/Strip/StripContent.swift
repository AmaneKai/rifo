import AppKit

// What sits inside the glass: the tabs, and at their right a label naming the mode while one is
// on. Laid out by hand: a constraint-sized child would pull the bar to its own height, as the
// tabs once did.
final class StripContent: NSView {
    let control: StripControl
    private let modeLabel = NSTextField(labelWithString: "")

    init(control: StripControl) {
        self.control = control
        super.init(frame: .zero)
        modeLabel.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        modeLabel.textColor = .controlAccentColor
        modeLabel.lineBreakMode = .byTruncatingTail
        modeLabel.isHidden = true
        addSubview(control)
        addSubview(modeLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("StripContent is never loaded from a nib")
    }

    func showMode(_ name: String?) {
        modeLabel.stringValue = name ?? ""
        modeLabel.isHidden = name == nil
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard !modeLabel.isHidden else {
            control.frame = bounds
            return
        }
        let labelSize = modeLabel.intrinsicContentSize
        let parts = bounds.divided(
            atDistance: labelSize.width + StripStyle.modeLabelPadding * 2, from: .maxXEdge)
        let labelWidth = max(0, parts.slice.width - StripStyle.modeLabelPadding * 2)
        modeLabel.frame = CGRect(
            x: min(parts.slice.maxX, parts.slice.minX + StripStyle.modeLabelPadding),
            y: (bounds.height - labelSize.height) / 2,
            width: labelWidth, height: labelSize.height)
        control.frame = parts.remainder
    }
}

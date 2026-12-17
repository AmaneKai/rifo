import AppKit

// A borderless, non-activating panel: clicking a tab must not take focus away from the
// window being switched to, and rifo never makes a tab of a window that is not standard.
final class StripPanel: NSPanel {
    let control = StripControl()
    let capsule: NSView
    private let content: StripContent

    init(screen: NSScreen) {
        content = StripContent(control: control)
        capsule = Self.makeCapsule(around: content)
        super.init(
            contentRect: Self.frame(on: screen), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        // Part of the desktop rather than floating above it: macOS keeps it off the spaces of
        // native full-screen apps, and any window that covers the band, such as a full-screen
        // video, simply covers the strip too.
        level = .normal
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        isMovable = false
        hasShadow = false
        isOpaque = false
        backgroundColor = .clear

        let root = NSView()
        root.addSubview(capsule)
        contentView = root
        capsule.frame = Self.capsuleFrame(in: root.bounds)
        capsule.autoresizingMask = [.width, .height]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // The strip is placed exactly; AppKit would otherwise nudge it to clear the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    // `mode` names a key mode that is on, such as resize, whose keys would otherwise take
    // plain letters with no sign of it.
    func show(_ tabs: ScreenTabs?, mode: String?) {
        control.show(tabs)
        content.showMode(mode)
        capsule.isHidden = (tabs?.tabs.isEmpty ?? true) && mode == nil
        ignoresMouseEvents = capsule.isHidden
        alphaValue = tabs?.isFocused == true || mode != nil ? 1 : StripStyle.unfocusedAlpha
    }

    static func frame(on screen: NSScreen) -> NSRect {
        frame(forVisibleFrame: screen.visibleFrame)
    }

    static func frame(forVisibleFrame visible: NSRect) -> NSRect {
        let height = max(0, min(StripStyle.height, visible.height))
        return NSRect(
            x: visible.minX, y: visible.maxY - height,
            width: max(0, visible.width), height: height)
    }

    static func capsuleFrame(in bounds: NSRect) -> NSRect {
        let width = max(0, bounds.width - StripStyle.margin.width * 2)
        let height = max(0, bounds.height - StripStyle.margin.height * 2)
        let x = bounds.minX + min(StripStyle.margin.width, max(0, bounds.width) / 2)
        let y = bounds.minY + min(StripStyle.margin.height, max(0, bounds.height) / 2)
        return NSRect(x: x, y: y, width: width, height: height)
    }

    // Liquid Glass where the system has it, the older frosted material otherwise.
    private static func makeCapsule(around content: NSView) -> NSView {
        let radius = (StripStyle.height - StripStyle.margin.height * 2) / 2
        content.autoresizingMask = [.width, .height]
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = radius
            glass.contentView = content
            return glass
        }
        let material = NSVisualEffectView()
        material.material = .headerView
        material.blendingMode = .behindWindow
        material.state = .active
        material.maskImage = pillMask(radius: radius)
        content.frame = material.bounds
        material.addSubview(content)
        return material
    }

    // Stretchable 3-part pill mask so NSVisualEffectView rounds its backdrop blur cleanly.
    static func pillMask(radius: CGFloat) -> NSImage {
        let size = NSSize(width: radius * 2 + 2, height: radius * 2)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: 0, left: radius, bottom: 0, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

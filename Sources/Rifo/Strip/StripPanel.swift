import AppKit

// A borderless, non-activating panel: clicking a tab must not take focus away from the
// window being switched to, and AeroSpace does not tile windows that are not standard.
final class StripPanel: NSPanel {
    let control = StripControl()
    private let capsule: NSView

    init(screen: NSScreen) {
        capsule = Self.makeCapsule(around: control)
        super.init(
            contentRect: Self.frame(on: screen), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        // Part of the desktop rather than floating above it: macOS keeps it off the spaces of
        // native full-screen apps, and any window that covers the band, such as a full-screen
        // video or AeroSpace's fullscreen without gaps, simply covers the strip too.
        level = .normal
        collectionBehavior = [.stationary, .ignoresCycle]
        hidesOnDeactivate = false
        isMovable = false
        hasShadow = false
        isOpaque = false
        backgroundColor = .clear

        let root = NSView()
        root.addSubview(capsule)
        contentView = root
        capsule.frame = root.bounds.insetBy(
            dx: StripStyle.margin.width, dy: StripStyle.margin.height)
        capsule.autoresizingMask = [.width, .height]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // The strip is placed exactly; AppKit would otherwise nudge it to clear the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    func show(_ content: ScreenTabs?) {
        control.show(content)
        capsule.isHidden = content?.tabs.isEmpty ?? true
        alphaValue = content?.isFocused == true ? 1 : StripStyle.unfocusedAlpha
    }

    static func frame(on screen: NSScreen) -> NSRect {
        let visible = screen.visibleFrame
        return NSRect(
            x: visible.minX, y: visible.maxY - StripStyle.height,
            width: visible.width, height: StripStyle.height)
    }

    // Liquid Glass where the system has it, the older frosted material otherwise.
    private static func makeCapsule(around control: NSView) -> NSView {
        let radius = (StripStyle.height - StripStyle.margin.height * 2) / 2
        control.autoresizingMask = [.width, .height]
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = radius
            glass.contentView = control
            return glass
        }
        let material = NSVisualEffectView()
        material.material = .headerView
        material.blendingMode = .behindWindow
        material.state = .active
        material.wantsLayer = true
        material.layer?.cornerRadius = radius
        material.layer?.masksToBounds = true
        control.frame = material.bounds
        material.addSubview(control)
        return material
    }
}

import Carbon.HIToolbox

struct HotKey {
    let command: Command
    let keyCode: Int
    let modifiers: Int

    // i3's keys, as rifo's users know them. docs/keymap.md also describes an ergonomic set.
    static let defaults = [
        HotKey(command: .prev, keyCode: kVK_ANSI_H, modifiers: optionKey),
        HotKey(command: .next, keyCode: kVK_ANSI_L, modifiers: optionKey),
        HotKey(command: .movePrev, keyCode: kVK_ANSI_H, modifiers: optionKey | shiftKey),
        HotKey(command: .moveNext, keyCode: kVK_ANSI_L, modifiers: optionKey | shiftKey),
        HotKey(command: .recent, keyCode: kVK_Tab, modifiers: optionKey),
        HotKey(command: .splitSideBySide, keyCode: kVK_ANSI_B, modifiers: optionKey | shiftKey),
        HotKey(command: .splitStacked, keyCode: kVK_ANSI_V, modifiers: optionKey | shiftKey),
    ]
}

// Carbon hotkeys are global and exclusive, so these keys must not also be bound in AeroSpace.
final class HotKeyCenter {
    private static let eventTypeCount = 1
    private static let signature: OSType = "RIFO".utf8.reduce(0) { code, byte in
        (code << 8) | OSType(byte)
    }

    private let bindings: [HotKey]
    private let onPress: (Command) -> Void
    private var references: [EventHotKeyRef] = []

    init(bindings: [HotKey], onPress: @escaping (Command) -> Void) {
        self.bindings = bindings
        self.onPress = onPress
    }

    func register() {
        var pressed = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed))
        // The center outlives the event loop, so an unretained pointer stays valid.
        let context = Unmanaged.passUnretained(self).toOpaque()
        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                let center = Unmanaged<HotKeyCenter>.fromOpaque(context).takeUnretainedValue()
                return center.handle(event)
            }, Self.eventTypeCount, &pressed, context, nil)
        guard handlerStatus == noErr else {
            Log.error("cannot install hotkey handler (\(handlerStatus))")
            return
        }
        for (index, binding) in bindings.enumerated() { register(binding, index: index) }
    }

    private func register(_ binding: HotKey, index: Int) {
        var reference: EventHotKeyRef?
        let id = EventHotKeyID(signature: Self.signature, id: UInt32(index))
        let status = RegisterEventHotKey(
            UInt32(binding.keyCode), UInt32(binding.modifiers), id,
            GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else {
            Log.error("hotkey \(binding.command.rawValue) is taken (\(status))")
            return
        }
        references.append(reference)
    }

    private func handle(_ event: EventRef?) -> OSStatus {
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event, EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID), nil,
            MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
        guard status == noErr else { return status }
        let index = Int(hotKeyID.id)
        guard hotKeyID.signature == Self.signature, bindings.indices.contains(index) else {
            return OSStatus(eventNotHandledErr)
        }
        onPress(bindings[index].command)
        return noErr
    }
}

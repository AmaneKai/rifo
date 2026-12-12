import Carbon.HIToolbox

struct HotKey {
    let command: Command
    let keyCode: Int
    let modifiers: Int

    // i3's keys, as rifo's users know them. docs/keymap.md also describes an ergonomic set.
    static let defaults: [HotKey] =
        [
            HotKey(command: .prev, keyCode: kVK_ANSI_H, modifiers: optionKey),
            HotKey(command: .next, keyCode: kVK_ANSI_L, modifiers: optionKey),
            HotKey(command: .movePrev, keyCode: kVK_ANSI_H, modifiers: optionKey | shiftKey),
            HotKey(command: .moveNext, keyCode: kVK_ANSI_L, modifiers: optionKey | shiftKey),
            HotKey(command: .recent, keyCode: kVK_Tab, modifiers: optionKey),
            HotKey(command: .splitSideBySide, keyCode: kVK_ANSI_B, modifiers: optionKey | shiftKey),
            HotKey(command: .splitStacked, keyCode: kVK_ANSI_V, modifiers: optionKey | shiftKey),
            HotKey(command: .newTerminal, keyCode: kVK_Return, modifiers: optionKey),
            HotKey(command: .close, keyCode: kVK_ANSI_Q, modifiers: optionKey),
            HotKey(command: .toggleFloat, keyCode: kVK_Space, modifiers: optionKey | shiftKey),
            HotKey(command: .toggleZoom, keyCode: kVK_ANSI_M, modifiers: optionKey),
            HotKey(command: .screenPrev, keyCode: kVK_ANSI_Comma, modifiers: optionKey),
            HotKey(command: .screenNext, keyCode: kVK_ANSI_Period, modifiers: optionKey),
            HotKey(
                command: .moveToScreenPrev, keyCode: kVK_ANSI_Comma,
                modifiers: optionKey | shiftKey),
            HotKey(
                command: .moveToScreenNext, keyCode: kVK_ANSI_Period,
                modifiers: optionKey | shiftKey),
            HotKey(command: .resize, keyCode: kVK_ANSI_R, modifiers: optionKey),
            HotKey(command: .scratchpad, keyCode: kVK_ANSI_Minus, modifiers: optionKey),
            HotKey(
                command: .moveToScratchpad, keyCode: kVK_ANSI_Minus,
                modifiers: optionKey | shiftKey),
        ] + tabKeys

    // Held only while resize mode is on, since they take plain letters from every app.
    static let resizeMode = [
        HotKey(command: .resizeNarrower, keyCode: kVK_ANSI_H, modifiers: 0),
        HotKey(command: .resizeTaller, keyCode: kVK_ANSI_J, modifiers: 0),
        HotKey(command: .resizeShorter, keyCode: kVK_ANSI_K, modifiers: 0),
        HotKey(command: .resizeWider, keyCode: kVK_ANSI_L, modifiers: 0),
        HotKey(command: .resizeDone, keyCode: kVK_Return, modifiers: 0),
        HotKey(command: .resizeDone, keyCode: kVK_Escape, modifiers: 0),
    ]

    private static let tabKeys: [HotKey] = {
        let digits = [
            kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7,
            kVK_ANSI_8, kVK_ANSI_9,
        ]
        let commands: [Command] = [.tab1, .tab2, .tab3, .tab4, .tab5, .tab6, .tab7, .tab8, .tab9]
        return zip(commands, digits).map { command, digit in
            HotKey(command: command, keyCode: digit, modifiers: optionKey)
        }
    }()
}

// Carbon hotkeys are global and exclusive: no other app sees these keys while rifo holds them.
final class HotKeyCenter {
    private static let eventTypeCount = 1
    private static let bitsPerByte = 8
    // Four characters packed into one number, as Carbon's four-character codes are.
    private static let signature: OSType = "RIFO".utf8.reduce(0) { code, byte in
        (code << bitsPerByte) | OSType(byte)
    }

    // Main keys first, then resize mode's, so a key's id is its index here.
    private let bindings: [HotKey]
    private let mainCount: Int
    private let onPress: (Command) -> Void
    private var mainReferences: [EventHotKeyRef] = []
    private var modeReferences: [EventHotKeyRef] = []

    init(main: [HotKey], resizeMode: [HotKey], onPress: @escaping (Command) -> Void) {
        bindings = main + resizeMode
        mainCount = main.count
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
        mainReferences = (0..<mainCount).compactMap(register)
    }

    // Resize mode's keys, held only while it is on.
    func setResizeMode(_ on: Bool) {
        modeReferences.forEach { UnregisterEventHotKey($0) }
        modeReferences = on ? (mainCount..<bindings.count).compactMap(register) : []
    }

    private func register(_ index: Int) -> EventHotKeyRef? {
        let binding = bindings[index]
        var reference: EventHotKeyRef?
        let id = EventHotKeyID(signature: Self.signature, id: UInt32(index))
        let status = RegisterEventHotKey(
            UInt32(binding.keyCode), UInt32(binding.modifiers), id,
            GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else {
            Log.error("hotkey \(binding.command.rawValue) is taken (\(status))")
            return nil
        }
        return reference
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

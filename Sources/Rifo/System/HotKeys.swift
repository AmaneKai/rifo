import Carbon.HIToolbox

// Carbon hotkeys are global and exclusive: no other app sees these keys while rifo holds them.
final class HotKeyCenter {
    private struct Binding {
        let chord: KeyChord
        let command: Command
    }

    private static let eventTypeCount = 1
    private static let bitsPerByte = 8
    // Four characters packed into one number, as Carbon's four-character codes are.
    private static let signature: OSType = "RIFO".utf8.reduce(0) { code, byte in
        (code << bitsPerByte) | OSType(byte)
    }

    private let onPress: (Command) -> Void
    // Main keys first, then resize mode's, so a key's id is its index here.
    private var bindings: [Binding] = []
    private var mainCount = 0
    private var mainReferences: [EventHotKeyRef] = []
    private var modeReferences: [EventHotKeyRef] = []

    init(onPress: @escaping (Command) -> Void) {
        self.onPress = onPress
    }

    // Listens for key presses; `bind` says which keys.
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
        if handlerStatus != noErr { Log.error("cannot install hotkey handler (\(handlerStatus))") }
    }

    // Replaces every key, as after the config file is read again. Resize mode's keys wait
    // until the mode is on.
    func bind(keys: [KeyChord: Command], resizeKeys: [KeyChord: Command]) {
        setResizeMode(false)
        mainReferences.forEach { UnregisterEventHotKey($0) }
        let main = keys.map { Binding(chord: $0.key, command: $0.value) }
        mainCount = main.count
        bindings = main + resizeKeys.map { Binding(chord: $0.key, command: $0.value) }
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
            UInt32(binding.chord.keyCode), UInt32(binding.chord.modifiers), id,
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

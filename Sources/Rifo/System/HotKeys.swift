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
    private var eventHandler: EventHandlerRef?
    // Monotonic ids ensure stale queued Carbon events from a previous bind never misdispatch.
    private var nextID: UInt32 = 1
    private var commandsByID: [UInt32: Command] = [:]
    private var resizeBindings: [Binding] = []
    private var mainEntries: [(id: UInt32, ref: EventHotKeyRef)] = []
    private var modeEntries: [(id: UInt32, ref: EventHotKeyRef)] = []

    var hasEventHandler: Bool { eventHandler != nil }
    var registeredCount: Int { commandsByID.count }

    init(onPress: @escaping (Command) -> Void) {
        self.onPress = onPress
    }

    deinit {
        setResizeMode(false)
        unregister(&mainEntries)
        if let eventHandler { RemoveEventHandler(eventHandler) }
    }

    // Listens for key presses; `bind` says which keys.
    func register() {
        guard eventHandler == nil else { return }
        var pressed = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed))
        // The center outlives the event loop, so an unretained pointer stays valid.
        let context = Unmanaged.passUnretained(self).toOpaque()
        var handler: EventHandlerRef?
        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                let center = Unmanaged<HotKeyCenter>.fromOpaque(context).takeUnretainedValue()
                return center.handle(event)
            }, Self.eventTypeCount, &pressed, context, &handler)
        if handlerStatus == noErr {
            eventHandler = handler
        } else {
            Log.error("cannot install hotkey handler (\(handlerStatus))")
        }
    }

    // Replaces every key, as after the config file is read again. Resize mode's keys wait
    // until the mode is on.
    func bind(keys: [KeyChord: Command], resizeKeys: [KeyChord: Command]) {
        setResizeMode(false)
        unregister(&mainEntries)
        guard eventHandler != nil else {
            resizeBindings = []
            return
        }
        let main = keys.map { Binding(chord: $0.key, command: $0.value) }
        resizeBindings = resizeKeys.map { Binding(chord: $0.key, command: $0.value) }
        mainEntries = main.compactMap(register)
    }

    // Resize mode's keys, held only while it is on.
    func setResizeMode(_ on: Bool) {
        unregister(&modeEntries)
        guard on, eventHandler != nil else { return }
        modeEntries = resizeBindings.compactMap(register)
    }

    private func unregister(_ entries: inout [(id: UInt32, ref: EventHotKeyRef)]) {
        for entry in entries {
            UnregisterEventHotKey(entry.ref)
            commandsByID.removeValue(forKey: entry.id)
        }
        entries.removeAll()
    }

    private func allocateID() -> UInt32 {
        var candidate = nextID
        while candidate == 0 || commandsByID[candidate] != nil {
            candidate = candidate &+ 1
        }
        nextID = candidate &+ 1
        return candidate
    }

    private func register(_ binding: Binding) -> (id: UInt32, ref: EventHotKeyRef)? {
        let hotkeyID = allocateID()
        var reference: EventHotKeyRef?
        let id = EventHotKeyID(signature: Self.signature, id: hotkeyID)
        let status = RegisterEventHotKey(
            UInt32(binding.chord.keyCode), UInt32(binding.chord.modifiers), id,
            GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else {
            Log.error(
                "hotkey \(binding.command.rawValue) (\(binding.chord)) is taken (\(status))")
            return nil
        }
        commandsByID[hotkeyID] = binding.command
        return (hotkeyID, reference)
    }

    private func handle(_ event: EventRef?) -> OSStatus {
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event, EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID), nil,
            MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
        guard status == noErr else { return status }
        guard hotKeyID.signature == Self.signature, let command = commandsByID[hotKeyID.id]
        else {
            return OSStatus(eventNotHandledErr)
        }
        onPress(command)
        return noErr
    }
}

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
    // The keys held now, by id. Ids are never used twice, so a press still queued for a key
    // that has been let go runs nothing.
    private var commands: [UInt32: Command] = [:]
    private var nextID: UInt32 = 0
    private var resizeBindings: [Binding] = []
    private var mainReferences: [UInt32: EventHotKeyRef] = [:]
    private var modeReferences: [UInt32: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?

    init(onPress: @escaping (Command) -> Void) {
        self.onPress = onPress
    }

    // Listens for key presses; `bind` says which keys.
    func register() {
        guard handler == nil else { return }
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
            }, Self.eventTypeCount, &pressed, context, &handler)
        if handlerStatus != noErr { Log.error("cannot install hotkey handler (\(handlerStatus))") }
    }

    // Replaces every key, as after the config file is read again. Resize mode's keys wait
    // until the mode is on.
    func bind(keys: [KeyChord: Command], resizeKeys: [KeyChord: Command]) {
        setResizeMode(false)
        release(&mainReferences)
        resizeBindings = resizeKeys.map { Binding(chord: $0.key, command: $0.value) }
        mainReferences = hold(keys.map { Binding(chord: $0.key, command: $0.value) })
    }

    // Resize mode's keys, held only while it is on.
    func setResizeMode(_ on: Bool) {
        release(&modeReferences)
        if on { modeReferences = hold(resizeBindings) }
    }

    private func hold(_ bindings: [Binding]) -> [UInt32: EventHotKeyRef] {
        var held: [UInt32: EventHotKeyRef] = [:]
        for binding in bindings {
            var reference: EventHotKeyRef?
            nextID += 1
            let id = EventHotKeyID(signature: Self.signature, id: nextID)
            let status = RegisterEventHotKey(
                UInt32(binding.chord.keyCode), UInt32(binding.chord.modifiers), id,
                GetApplicationEventTarget(), 0, &reference)
            guard status == noErr, let reference else {
                Log.error("hotkey \(binding.command.rawValue) is taken (\(status))")
                continue
            }
            held[nextID] = reference
            commands[nextID] = binding.command
        }
        return held
    }

    private func release(_ held: inout [UInt32: EventHotKeyRef]) {
        for (id, reference) in held {
            UnregisterEventHotKey(reference)
            commands[id] = nil
        }
        held = [:]
    }

    private func handle(_ event: EventRef?) -> OSStatus {
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event, EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID), nil,
            MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
        guard status == noErr else { return status }
        guard hotKeyID.signature == Self.signature, let command = commands[hotKeyID.id] else {
            return OSStatus(eventNotHandledErr)
        }
        onPress(command)
        return noErr
    }
}

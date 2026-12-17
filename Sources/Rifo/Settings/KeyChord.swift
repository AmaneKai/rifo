import Carbon.HIToolbox

// A key with its modifiers, written in the config file as "alt-shift-h". Keys are named by
// their position on a US keyboard, which is how macOS identifies them.
struct KeyChord: Hashable, CustomStringConvertible {
    let keyCode: Int
    let modifiers: Int

    private static let canonicalModifiers: [(flag: Int, name: String)] = [
        (optionKey, "alt"), (shiftKey, "shift"), (cmdKey, "cmd"), (controlKey, "ctrl"),
    ]

    private static let modifierNames: [String: Int] = [
        "alt": optionKey, "option": optionKey, "shift": shiftKey,
        "cmd": cmdKey, "command": cmdKey, "ctrl": controlKey, "control": controlKey,
    ]

    private static let keyCodes: [String: Int] = [
        "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D, "e": kVK_ANSI_E,
        "f": kVK_ANSI_F, "g": kVK_ANSI_G, "h": kVK_ANSI_H, "i": kVK_ANSI_I, "j": kVK_ANSI_J,
        "k": kVK_ANSI_K, "l": kVK_ANSI_L, "m": kVK_ANSI_M, "n": kVK_ANSI_N, "o": kVK_ANSI_O,
        "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R, "s": kVK_ANSI_S, "t": kVK_ANSI_T,
        "u": kVK_ANSI_U, "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X, "y": kVK_ANSI_Y,
        "z": kVK_ANSI_Z,
        "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4,
        "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
        "minus": kVK_ANSI_Minus, "equal": kVK_ANSI_Equal, "comma": kVK_ANSI_Comma,
        "period": kVK_ANSI_Period, "slash": kVK_ANSI_Slash, "backslash": kVK_ANSI_Backslash,
        "semicolon": kVK_ANSI_Semicolon, "quote": kVK_ANSI_Quote, "grave": kVK_ANSI_Grave,
        "leftbracket": kVK_ANSI_LeftBracket, "rightbracket": kVK_ANSI_RightBracket,
        "enter": kVK_Return, "return": kVK_Return, "esc": kVK_Escape, "escape": kVK_Escape,
        "space": kVK_Space, "tab": kVK_Tab, "backspace": kVK_Delete,
        "left": kVK_LeftArrow, "right": kVK_RightArrow, "up": kVK_UpArrow, "down": kVK_DownArrow,
    ]

    private static let keyNames: [Int: String] = Dictionary(
        keyCodes.map { ($0.value, $0.key) },
        uniquingKeysWith: { first, second in max(first, second) })

    var hasModifier: Bool { modifiers != 0 }

    var description: String {
        var parts = Self.canonicalModifiers.compactMap {
            modifiers & $0.flag != 0 ? $0.name : nil
        }
        parts.append(Self.keyNames[keyCode] ?? "key(\(keyCode))")
        return parts.joined(separator: "-")
    }

    init(keyCode: Int, modifiers: Int) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    // Nil unless every part is known: modifiers first, the key last.
    init?(_ text: String) {
        var parts = text.lowercased().split(separator: "-", omittingEmptySubsequences: false)
            .map(String.init)
        guard let key = parts.popLast(), let keyCode = Self.keyCodes[key] else { return nil }
        var modifiers = 0
        for part in parts {
            guard let modifier = Self.modifierNames[part] else { return nil }
            modifiers |= modifier
        }
        self.init(keyCode: keyCode, modifiers: modifiers)
    }
}

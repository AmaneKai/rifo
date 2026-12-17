// AppKit rather than Foundation: see ModelStoreTests.
import AppKit
import Carbon.HIToolbox
import Testing

@testable import Rifo

struct KeyChordTests {
    @Test func modifiersComeBeforeTheKey() {
        let chord = KeyChord("alt-shift-h")
        #expect(chord == KeyChord(keyCode: kVK_ANSI_H, modifiers: optionKey | shiftKey))
        #expect(KeyChord("Option-Shift-H") == chord)
    }

    @Test func anythingUnknownIsNoKey() {
        #expect(KeyChord("alt-nope") == nil)
        #expect(KeyChord("hyper-h") == nil)
        #expect(KeyChord("alt-") == nil)
        #expect(KeyChord("") == nil)
    }
}

struct ConfigLineTests {
    @Test func wordsAreSplitOnSpaces() {
        #expect(ConfigLine.words("  bind   alt-j  next ") == ["bind", "alt-j", "next"])
    }

    @Test func quotesKeepSpacesAndTheOtherQuote() {
        let words = ConfigLine.words(#"run -e 'tell "Ghostty" now' "a \"b\" c" ''"#)
        #expect(words == ["run", "-e", #"tell "Ghostty" now"#, #"a "b" c"#, ""])
    }

    @Test func aHashStartsACommentOnlyAtTheStartOfAWord() {
        #expect(ConfigLine.words("float a#b # note") == ["float", "a#b"])
        #expect(ConfigLine.words("# all of it") == [])
    }

    @Test func anOpenQuoteIsNotALine() {
        #expect(ConfigLine.words("terminal 'open") == nil)
    }
}

struct SettingsFileTests {
    private func command(_ keys: [KeyChord: Command], _ name: String) -> Command? {
        KeyChord(name).flatMap { keys[$0] }
    }

    @Test func everyDefaultKeyNameIsUnderstood() {
        #expect(Settings().keys.count == 28)
        #expect(Settings().resizeKeys.count == 6)
    }

    @Test func anEmptyFileKeepsEveryDefault() {
        #expect(SettingsFile.parse("") == SettingsFile.Result())
    }

    @Test func settingsAndCommentsAreRead() {
        let result = SettingsFile.parse(
            """
            # mine
            terminal open -a kitty
            float-scale 0.5   # smaller
            float org.example.mixer
            unfloat com.apple.garageband10
            """)
        #expect(result.problems.isEmpty)
        #expect(result.settings.terminal == ["open", "-a", "kitty"])
        #expect(result.settings.floatScale == 0.5)
        #expect(
            result.settings.floatingApps == ["com.image-line.flstudio", "org.example.mixer"])
        #expect(result.settings.resizeStep == Settings().resizeStep)
    }

    @Test func keysChangeOneAtATime() {
        let result = SettingsFile.parse("bind alt-j next\nunbind alt-q\nresize-unbind h")
        #expect(result.problems.isEmpty)
        #expect(command(result.settings.keys, "alt-j") == .next)
        #expect(command(result.settings.keys, "alt-q") == nil)
        #expect(command(result.settings.keys, "alt-h") == .prev)
        #expect(command(result.settings.resizeKeys, "h") == nil)
    }

    @Test func aWrongLineIsNumberedAndTheRestStillApplies() {
        let result = SettingsFile.parse(
            """
            float-scale 7
            terminl x
            resize-step 20
            bind j next
            bind alt-x fly
            bind alt-zz next
            terminal 'open
            """)
        #expect(result.problems.count == 6)
        #expect(result.problems.first?.hasPrefix("line 1:") == true)
        #expect(result.problems.last == "line 7: a quote is not closed")
        #expect(result.settings.floatScale == Settings().floatScale)
        #expect(result.settings.resizeStep == 20)
        #expect(result.settings.keys == Settings().keys)
    }

    // The example people copy must itself be valid, and say the defaults.
    @Test func theExampleFileIsTheDefaults() {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let example = tests.appendingPathComponent("../../docs/config.example")
        #expect(SettingsFile(path: example.standardized.path).load() == SettingsFile.Result())
    }
}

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

    @Test func cmdAndCtrlModifiersAndHasModifier() {
        let chord = KeyChord("cmd-ctrl-a")
        #expect(chord == KeyChord(keyCode: kVK_ANSI_A, modifiers: cmdKey | controlKey))
        #expect(KeyChord("command-control-a") == chord)
        #expect(chord?.hasModifier == true)
        #expect(KeyChord("h")?.hasModifier == false)
    }

    @Test func modifierOnlyAndDoubleHyphensAreInvalid() {
        #expect(KeyChord("alt") == nil)
        #expect(KeyChord("cmd-shift") == nil)
        #expect(KeyChord("alt--h") == nil)
        #expect(KeyChord("-h") == nil)
        #expect(KeyChord("alt-h-") == nil)
    }

    @Test func modifierOrderDoesNotMatter() {
        #expect(KeyChord("shift-alt-h") == KeyChord("alt-shift-h"))
        #expect(KeyChord("ctrl-cmd-shift-alt-h") == KeyChord("alt-shift-cmd-ctrl-h"))
        #expect(KeyChord("alt-alt-h") == KeyChord("alt-h"))
    }

    @Test func punctuationArrowsAndSpecialKeysAreRecognised() {
        let expected: [(String, Int)] = [
            ("minus", kVK_ANSI_Minus), ("equal", kVK_ANSI_Equal),
            ("comma", kVK_ANSI_Comma), ("period", kVK_ANSI_Period),
            ("slash", kVK_ANSI_Slash), ("backslash", kVK_ANSI_Backslash),
            ("semicolon", kVK_ANSI_Semicolon), ("quote", kVK_ANSI_Quote),
            ("grave", kVK_ANSI_Grave), ("leftbracket", kVK_ANSI_LeftBracket),
            ("rightbracket", kVK_ANSI_RightBracket), ("enter", kVK_Return),
            ("return", kVK_Return), ("esc", kVK_Escape), ("escape", kVK_Escape),
            ("space", kVK_Space), ("tab", kVK_Tab), ("backspace", kVK_Delete),
            ("left", kVK_LeftArrow), ("right", kVK_RightArrow),
            ("up", kVK_UpArrow), ("down", kVK_DownArrow),
            ("0", kVK_ANSI_0), ("9", kVK_ANSI_9),
        ]
        for (name, keyCode) in expected {
            #expect(KeyChord("cmd-\(name)") == KeyChord(keyCode: keyCode, modifiers: cmdKey))
        }
    }

    @Test func descriptionFormatsModifiersAndKeyName() {
        #expect(KeyChord("alt-shift-h")?.description == "alt-shift-h")
        #expect(KeyChord("Option-Shift-H")?.description == "alt-shift-h")
        #expect(KeyChord("cmd-ctrl-a")?.description == "cmd-ctrl-a")
        #expect(KeyChord("return")?.description == "return")
        #expect(KeyChord("escape")?.description == "escape")
        #expect(KeyChord("space")?.description == "space")
        #expect(KeyChord(keyCode: 999, modifiers: optionKey).description == "alt-key(999)")
        for chord in Settings().keys.keys {
            #expect(KeyChord(chord.description) == chord)
        }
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
        #expect(ConfigLine.words(#"terminal "open"#) == nil)
        #expect(ConfigLine.parse("terminal 'open") == .failure(.unclosedQuote))
        #expect(ConfigLine.parse(#"terminal "open"#) == .failure(.unclosedQuote))
        #expect(ConfigLine.parse(##"terminal "open\"##) == .failure(.unclosedQuote))
    }

    @Test func trailingLoneBackslashIsReportedSeparately() {
        #expect(ConfigLine.words("terminal open\\") == nil)
        #expect(ConfigLine.parse("terminal open\\") == .failure(.trailingBackslash))
    }

    @Test func escapedCharactersOutsideQuotesAreKeptLiterally() {
        let words = ConfigLine.words(##"terminal a\ b c\\d \#e"##)
        #expect(words == ["terminal", "a b", #"c\d"#, "#e"])
    }

    @Test func emptyAndAdjacentQuotesJoinIntoWords() {
        #expect(ConfigLine.words(#"a "" '' b"#) == ["a", "", "", "b"])
        #expect(ConfigLine.words(#"'foo'"bar"baz"#) == ["foobarbaz"])
        #expect(ConfigLine.words(#"a""b"#) == ["ab"])
    }

    @Test func doubleQuotesOnlyUnescapeQuotesAndBackslashes() {
        #expect(ConfigLine.words(#""a\"b\\c\nd\ e""#) == [#"a"b\c\nd\ e"#])
        #expect(ConfigLine.words(#""\\""#) == [#"\"#])
        #expect(ConfigLine.parse(##""\"##) == .failure(.unclosedQuote))
        #expect(ConfigLine.words(#"'a\"b\\c\n'"#) == [#"a\"b\\c\n"#])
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

    @Test func missingFileUsesDefaults() {
        #expect(SettingsFile(path: "/nonexistent/rifo/config").load() == SettingsFile.Result())
    }

    @Test func emptyProgramAndBundleIDsAreRejected() {
        let result = SettingsFile.parse(
            """
            terminal
            terminal ""
            terminal "" --flag
            float ""
            unfloat ""
            """)
        #expect(result.problems.count == 5)
        #expect(result.settings == Settings())
    }

    @Test func resizeBindAndTimeoutApply() {
        let result = SettingsFile.parse(
            """
            resize-bind y resize-narrower
            resize-bind alt-y resize-wider
            resize-timeout 12.5
            """)
        #expect(result.problems.isEmpty)
        #expect(command(result.settings.resizeKeys, "y") == .resizeNarrower)
        #expect(command(result.settings.resizeKeys, "alt-y") == .resizeWider)
        #expect(result.settings.resizeModeTimeout == 12.5)
    }

    @Test func numericBoundariesAndInvalidNumbersAreChecked() {
        let low = SettingsFile.parse("float-scale 0.1\nresize-step 1\nresize-timeout 1")
        #expect(low.problems.isEmpty)
        #expect(low.settings.floatScale == 0.1)
        #expect(low.settings.resizeStep == 1)
        #expect(low.settings.resizeModeTimeout == 1)

        let high = SettingsFile.parse("float-scale 1\nresize-step 500\nresize-timeout 600")
        #expect(high.problems.isEmpty)
        #expect(high.settings.floatScale == 1)
        #expect(high.settings.resizeStep == 500)
        #expect(high.settings.resizeModeTimeout == 600)

        let bad = SettingsFile.parse(
            """
            float-scale 0.09
            float-scale 1.01
            float-scale abc
            resize-step 0.9
            resize-step 500.1
            resize-step -5
            resize-timeout 0.9
            resize-timeout 600.1
            resize-timeout nan
            """)
        #expect(bad.problems.count == 9)
        #expect(bad.settings == Settings())
    }

    @Test func wrongArityIsRejected() {
        let result = SettingsFile.parse(
            """
            float
            float a b
            unfloat
            unfloat a b
            bind alt-j
            bind alt-j next extra
            unbind
            unbind a b
            resize-bind y
            resize-bind y resize-wider extra
            resize-unbind
            resize-unbind h j
            float-scale
            float-scale 0.5 0.6
            """)
        #expect(result.problems.count == 14)
        #expect(result.settings == Settings())
    }

    @Test func conflictsBetweenBindAndResizeBindAreRejected() {
        let conflict = SettingsFile.parse(
            """
            resize-bind alt-h resize-wider
            resize-bind alt-j resize-wider
            bind alt-j next
            """)
        #expect(conflict.problems.count == 2)
        #expect(conflict.problems[0].hasPrefix("line 1:"))
        #expect(conflict.problems[1].hasPrefix("line 3:"))
        #expect(command(conflict.settings.resizeKeys, "alt-h") == nil)
        #expect(command(conflict.settings.resizeKeys, "alt-j") == .resizeWider)
        #expect(command(conflict.settings.keys, "alt-j") == nil)

        let resolved = SettingsFile.parse(
            """
            unbind alt-h
            resize-bind alt-h resize-wider
            resize-bind alt-j resize-wider
            resize-unbind alt-j
            bind alt-j next
            bind alt-q close
            """)
        #expect(resolved.problems.isEmpty)
        #expect(command(resolved.settings.keys, "alt-h") == nil)
        #expect(command(resolved.settings.resizeKeys, "alt-h") == .resizeWider)
        #expect(command(resolved.settings.resizeKeys, "alt-j") == nil)
        #expect(command(resolved.settings.keys, "alt-j") == .next)
    }

    @Test func crlfAndTrailingBackslashAreHandled() {
        let result = SettingsFile.parse("float-scale 0.5\r\nresize-step 25\r\nterminal open\\")
        #expect(result.problems == ["line 3: line ends with a trailing backslash"])
        #expect(result.settings.floatScale == 0.5)
        #expect(result.settings.resizeStep == 25)
    }

    @Test func bomAtStartOfFileIsStripped() {
        #expect(SettingsFile.parse("\u{FEFF}") == SettingsFile.Result())
        let result = SettingsFile.parse("\u{FEFF}float-scale 0.5\nresize-step 25")
        #expect(result.problems.isEmpty)
        #expect(result.settings.floatScale == 0.5)
        #expect(result.settings.resizeStep == 25)
    }

    @Test func whitespaceOnlyProgramAndBundleIDsAreRejected() {
        let result = SettingsFile.parse(
            """
            terminal "   "
            terminal "\t"
            terminal "  " --flag
            float "   "
            unfloat " \t "
            """)
        #expect(result.problems.count == 5)
        #expect(result.settings == Settings())
    }

    @Test func loadReadsValidFileAndReportsDirectoryAsUnreadable() throws {
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent(
            "rifo-settings-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: directory) }

        let dirResult = SettingsFile(path: directory.path).load()
        #expect(dirResult.settings == Settings())
        #expect(dirResult.problems.count == 1)
        #expect(dirResult.problems.first?.contains("cannot read") == true)

        let config = directory.appendingPathComponent("config")
        try "float-scale 0.5\nresize-step 25\n".write(to: config, atomically: true, encoding: .utf8)
        let fileResult = SettingsFile(path: config.path).load()
        #expect(fileResult.problems.isEmpty)
        #expect(fileResult.settings.floatScale == 0.5)
        #expect(fileResult.settings.resizeStep == 25)
    }
}

import Foundation

// The config file: one setting per line, in the manner of i3's. Anything left out keeps its
// default, and a wrong line is reported with its number and changes nothing: a typo must never
// leave rifo without its keys.
struct SettingsFile {
    struct Result: Equatable {
        var settings = Settings()
        var problems: [String] = []
        // The file could not be used at all, so what was loaded before should stay.
        var isRejected = false
    }

    // What one line may say. Its words after the first are the arguments.
    private enum Keyword: String {
        case terminal, float, unfloat, bind, unbind
        case resizeBind = "resize-bind"
        case resizeUnbind = "resize-unbind"
        case floatScale = "float-scale"
        case resizeStep = "resize-step"
        case resizeTimeout = "resize-timeout"
    }

    private struct Problem: Error {
        let message: String
    }

    private static let floatScaleRange = 0.1...1.0
    private static let resizeStepRange = 1.0...500.0
    private static let resizeTimeoutRange = 1.0...600.0

    let path: String

    // A missing file is not a problem: it just means the defaults.
    func load() -> Result {
        guard FileManager.default.fileExists(atPath: path) else { return Result() }
        if let reason = distrust() {
            return Result(problems: ["\(path) \(reason); not used"], isRejected: true)
        }
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else {
            return Result(problems: ["cannot read \(path) as text"], isRejected: true)
        }
        return Self.parse(text)
    }

    // The file names a program to run, so no one but the user may be able to change it.
    private func distrust() -> String? {
        var status = stat()
        guard stat(path, &status) == 0 else { return "cannot be checked" }
        if status.st_mode & S_IFMT != S_IFREG { return "is not a file" }
        if status.st_uid != getuid(), status.st_uid != 0 { return "belongs to another user" }
        if status.st_mode & (S_IWGRP | S_IWOTH) != 0 { return "can be changed by others" }
        if status.st_size > Config.maxSettingsSize { return "is too large" }
        return nil
    }

    static func parse(_ text: String) -> Result {
        var result = Result()
        let content = text.hasPrefix("\u{FEFF}") ? text.dropFirst() : text[...]
        let lines = content.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        for (index, line) in lines.enumerated() {
            do {
                try read(String(line), into: &result.settings)
            } catch {
                let reason = (error as? Problem)?.message ?? "\(error)"
                result.problems.append("line \(index + 1): \(reason)")
            }
        }
        return result
    }

    private static func read(_ line: String, into settings: inout Settings) throws {
        var words: [String]
        switch ConfigLine.parse(line) {
        case .success(let parsed): words = parsed
        case .failure(.unclosedQuote): throw Problem(message: "a quote is not closed")
        case .failure(.trailingBackslash):
            throw Problem(message: "line ends with a trailing backslash")
        }
        guard !words.isEmpty else { return }
        let name = words.removeFirst()
        guard let keyword = Keyword(rawValue: name) else {
            throw Problem(message: "unknown setting \"\(name)\"")
        }
        try apply(keyword, words, to: &settings)
    }

    private static func apply(
        _ keyword: Keyword, _ words: [String], to settings: inout Settings
    ) throws {
        switch keyword {
        case .terminal:
            guard let program = words.first,
                !program.trimmingCharacters(in: .whitespaces).isEmpty
            else {
                throw Problem(message: "terminal needs a command")
            }
            settings.terminal = words
        case .float: settings.floatingApps.insert(try bundleID(words, keyword))
        case .unfloat: settings.floatingApps.remove(try bundleID(words, keyword))
        case .bind:
            try bind(
                words, in: &settings.keys, conflicting: settings.resizeKeys, needsModifier: true)
        case .resizeBind:
            try bind(
                words, in: &settings.resizeKeys, conflicting: settings.keys, needsModifier: false)
        case .unbind: settings.keys[try chord(single(words, keyword))] = nil
        case .resizeUnbind: settings.resizeKeys[try chord(single(words, keyword))] = nil
        case .floatScale:
            settings.floatScale = try number(words, keyword, floatScaleRange)
        case .resizeStep:
            settings.resizeStep = try number(words, keyword, resizeStepRange)
        case .resizeTimeout:
            settings.resizeModeTimeout = try number(words, keyword, resizeTimeoutRange)
        }
    }

    private static func bind(
        _ words: [String], in keys: inout [KeyChord: Command],
        conflicting otherKeys: [KeyChord: Command], needsModifier: Bool
    ) throws {
        guard words.count == 2 else { throw Problem(message: "expected a key and a command") }
        let chord = try chord(words[0])
        // A plain letter held everywhere could no longer be typed.
        guard chord.hasCommandModifier || !needsModifier else {
            throw Problem(message: "\"\(words[0])\" needs alt, ctrl or cmd")
        }
        guard let command = Command(rawValue: words[1]) else {
            throw Problem(message: "unknown command \"\(words[1])\"")
        }
        if let existing = otherKeys[chord] {
            let table = needsModifier ? "resize-bind" : "bind"
            throw Problem(
                message: "\"\(words[0])\" is already bound to \(existing.rawValue) in \(table)")
        }
        keys[chord] = command
    }

    private static func chord(_ name: String) throws -> KeyChord {
        guard let chord = KeyChord(name) else { throw Problem(message: "unknown key \"\(name)\"") }
        return chord
    }

    private static func bundleID(_ words: [String], _ keyword: Keyword) throws -> String {
        let value = try single(words, keyword)
        guard !value.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw Problem(message: "\(keyword.rawValue) needs a bundle id")
        }
        return value
    }

    private static func single(_ words: [String], _ keyword: Keyword) throws -> String {
        guard words.count == 1, let word = words.first else {
            throw Problem(message: "\(keyword.rawValue) takes one value")
        }
        return word
    }

    private static func number(
        _ words: [String], _ keyword: Keyword, _ range: ClosedRange<Double>
    ) throws -> Double {
        guard let number = Double(try single(words, keyword)), range.contains(number) else {
            throw Problem(
                message: "\(keyword.rawValue) must be a number from "
                    + "\(range.lowerBound) to \(range.upperBound)")
        }
        return number
    }
}

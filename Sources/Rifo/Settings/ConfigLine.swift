// Splits a line of the config file into words, the way a shell would for the simple cases:
// single quotes keep everything, double quotes allow \" and \\, and a # that starts a word
// begins a comment.
enum ConfigLine {
    enum ParseError: Error, Equatable {
        case unclosedQuote
        case trailingBackslash
    }

    private struct Splitter {
        var words: [String] = []
        // Nil between words; an empty string inside one, so '' is a word.
        var word: String?
        var quote: Character?
        var escaped = false

        // False once the rest of the line is a comment.
        mutating func read(_ character: Character) -> Bool {
            if let open = quote {
                readQuoted(character, open)
            } else if escaped {
                append(character)
                escaped = false
            } else if character == "#", word == nil {
                return false
            } else {
                readPlain(character)
            }
            return true
        }

        mutating func end() {
            if let word { words.append(word) }
            word = nil
        }

        private mutating func readQuoted(_ character: Character, _ open: Character) {
            if escaped {
                if character != "\"", character != "\\" { append("\\") }
                append(character)
                escaped = false
            } else if character == open {
                quote = nil
            } else if character == "\\", open == "\"" {
                escaped = true
            } else {
                append(character)
            }
        }

        private mutating func readPlain(_ character: Character) {
            if character.isWhitespace {
                end()
            } else if character == "\"" || character == "'" {
                quote = character
                word = word ?? ""
            } else if character == "\\" {
                escaped = true
            } else {
                append(character)
            }
        }

        private mutating func append(_ character: Character) {
            word = (word ?? "") + String(character)
        }
    }

    static func parse(_ line: String) -> Result<[String], ParseError> {
        var splitter = Splitter()
        for character in line {
            guard splitter.read(character) else { break }
        }
        if splitter.quote != nil { return .failure(.unclosedQuote) }
        if splitter.escaped { return .failure(.trailingBackslash) }
        splitter.end()
        return .success(splitter.words)
    }

    // Nil when a quote is never closed or the line ends in a lone backslash.
    static func words(_ line: String) -> [String]? {
        try? parse(line).get()
    }
}

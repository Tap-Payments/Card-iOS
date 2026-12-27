//
//  CallbackEntry.swift
//  TapCardCheckoutExample
//
//  One callback received from the card, and how its data reads in the Callbacks list.
//

import Foundation

struct CallbackEntry {
    enum Kind { case none, text, json }
    enum Tone { case success, error, warning, info, action, neutral }

    let name: String
    /// The data exactly as the SDK sent it
    let data: String
    let kind: Kind
    /// The data to read in full: JSON is indented, anything else is kept as received
    let body: String

    private static let previewLength = 300
    private static let longTextLength = 120

    init(name: String, data: String = "") {
        self.name = name
        self.data = data
        if let json = Self.indentedJSON(data) {
            kind = .json
            body = json
        } else {
            kind = data.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .none : .text
            body = data
        }
    }

    /// A short version for the list
    var preview: String { String(data.prefix(Self.previewLength)) }

    /// The callback as one piece of text, for Copy callbacks
    var line: String { kind == .none ? name : "\(name) \(data)" }

    /// The title of the button that opens the full data, nil when the row already shows all of it
    var openTitle: String? {
        switch kind {
        case .json: return "View JSON"
        case .text: return data.count > Self.longTextLength || data.contains("\n") ? "See more" : nil
        case .none: return nil
        }
    }

    var tone: Tone {
        switch name {
        case "onSuccess": return .success
        case "onError": return .error
        case "onCanceled", "onInvalidInput": return .warning
        case "onBinIdentification", "onThreeDSRedirect": return .info
        case "onScannerClick", "onChangeSaveCard": return .action
        default: return .neutral
        }
    }

    /// Indents a JSON object or array, nil when the text is not one. It only changes the spaces, since
    /// JSONSerialization would reorder the keys and rewrite the numbers
    static func indentedJSON(_ text: String) -> String? {
        guard (try? JSONSerialization.jsonObject(with: Data(text.utf8))) != nil else { return nil }
        var result = ""
        var depth = 0
        var inString = false
        var escaped = false
        var justOpened = false
        func newLine() { result += "\n" + String(repeating: "  ", count: depth) }

        for character in text.unicodeScalars {
            if inString {
                result.unicodeScalars.append(character)
                if escaped {
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "\"" {
                    inString = false
                }
                continue
            }
            switch character {
            case " ", "\n", "\r", "\t":
                continue
            case "}", "]":
                depth -= 1
                // An empty object or array stays on one line
                if !justOpened { newLine() }
                justOpened = false
                result.unicodeScalars.append(character)
                continue
            default:
                break
            }
            if justOpened { newLine() }
            justOpened = false
            result.unicodeScalars.append(character)
            switch character {
            case "{", "[":
                depth += 1
                justOpened = true
            case ",": newLine()
            case ":": result += " "
            case "\"": inString = true
            default: break
            }
        }
        return result
    }
}

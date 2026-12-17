import Carbon
import Foundation

/// The names are also used in the F75 Mac Driver's portable shortcut format.
struct MacroShortcut: Equatable {
    static let modifiers = ["Control", "Alt", "Shift", "Command"]
    static let symbols = ["Control": "⌃", "Alt": "⌥", "Shift": "⇧", "Command": "⌘"]
    static let codes: [String: Int] = [
        "A": kVK_ANSI_A, "B": kVK_ANSI_B, "C": kVK_ANSI_C, "D": kVK_ANSI_D,
        "E": kVK_ANSI_E, "F": kVK_ANSI_F, "G": kVK_ANSI_G, "H": kVK_ANSI_H,
        "I": kVK_ANSI_I, "J": kVK_ANSI_J, "K": kVK_ANSI_K, "L": kVK_ANSI_L,
        "M": kVK_ANSI_M, "N": kVK_ANSI_N, "O": kVK_ANSI_O, "P": kVK_ANSI_P,
        "Q": kVK_ANSI_Q, "R": kVK_ANSI_R, "S": kVK_ANSI_S, "T": kVK_ANSI_T,
        "U": kVK_ANSI_U, "V": kVK_ANSI_V, "W": kVK_ANSI_W, "X": kVK_ANSI_X,
        "Y": kVK_ANSI_Y, "Z": kVK_ANSI_Z, "0": kVK_ANSI_0, "1": kVK_ANSI_1,
        "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4, "5": kVK_ANSI_5,
        "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
        "F1": kVK_F1, "F2": kVK_F2, "F3": kVK_F3, "F4": kVK_F4,
        "F5": kVK_F5, "F6": kVK_F6, "F7": kVK_F7, "F8": kVK_F8,
        "F9": kVK_F9, "F10": kVK_F10, "F11": kVK_F11, "F12": kVK_F12,
        "Space": kVK_Space, "Return": kVK_Return, "Tab": kVK_Tab, "Escape": kVK_Escape,
        "Backspace": kVK_Delete, "Delete": kVK_ForwardDelete, "Home": kVK_Home, "End": kVK_End,
        "Up": kVK_UpArrow, "Down": kVK_DownArrow, "Left": kVK_LeftArrow, "Right": kVK_RightArrow,
        "PageUp": kVK_PageUp, "PageDown": kVK_PageDown, "-": kVK_ANSI_Minus, "=": kVK_ANSI_Equal,
        "[": kVK_ANSI_LeftBracket, "]": kVK_ANSI_RightBracket, "/": kVK_ANSI_Slash, "\\": kVK_ANSI_Backslash,
        ",": kVK_ANSI_Comma, ".": kVK_ANSI_Period, "`": kVK_ANSI_Grave, "'": kVK_ANSI_Quote, ";": kVK_ANSI_Semicolon
    ]
    var held: Set<String>
    var key: String

    init(_ value: String) {
        let parts = value.components(separatedBy: "+")
        key = parts.last ?? ""
        held = Set(parts.dropLast().map { $0 == "Option" ? "Alt" : $0 })
    }

    var parts: [String] { Self.modifiers.filter(held.contains) + [key] }
    var string: String { parts.joined(separator: "+") }
    var display: String { parts.map { Self.symbols[$0] ?? $0 }.joined() }
    var valid: Bool {
        Self.codes[key] != nil && held.isSubset(of: Self.modifiers)
            && !held.isDisjoint(with: ["Control", "Command", "Alt"])
    }
    var flags: UInt32 {
        let masks = ["Command": cmdKey, "Alt": optionKey, "Control": controlKey, "Shift": shiftKey]
        return UInt32(held.reduce(0) { $0 | (masks[$1] ?? 0) })
    }
}

struct TextMacro: Identifiable, Codable {
    let id = UUID()
    var name: String
    var shortcut: String
    var text: String
    var enabled: Bool
    var pressEnter: Bool

    init(name: String = "New macro", shortcut: String = "Control+Alt+", text: String = "",
         enabled: Bool = true, pressEnter: Bool = false) {
        self.name = name
        self.shortcut = shortcut
        self.text = text
        self.enabled = enabled
        self.pressEnter = pressEnter
    }

    enum CodingKeys: String, CodingKey { case name, shortcut, text, enabled, pressEnter }
    private enum Legacy: String, CodingKey { case accelerator }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let alias = try decoder.container(keyedBy: Legacy.self)
        name = try fields.decodeIfPresent(String.self, forKey: .name) ?? ""
        shortcut = try fields.decodeIfPresent(String.self, forKey: .shortcut)
            ?? alias.decodeIfPresent(String.self, forKey: .accelerator) ?? "Control+Alt+"
        text = try fields.decode(String.self, forKey: .text)
        enabled = try fields.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        pressEnter = try fields.decodeIfPresent(Bool.self, forKey: .pressEnter) ?? false
    }

    var trigger: MacroShortcut { MacroShortcut(shortcut) }
    var tooLong: Bool { text.utf16.count > 20_000 }

    func expanded(at date: Date = Date()) -> String {
        text.replacingOccurrences(of: "{{date}}", with: date.formatted(date: .abbreviated, time: .omitted))
            .replacingOccurrences(of: "{{time}}", with: date.formatted(date: .omitted, time: .shortened))
    }
}

struct MacroFile: Codable {
    var f75Macros: Int? = 1
    var macros: [TextMacro]

    func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Imported shortcuts are always paused until the user reviews and enables each one.
    static func load(_ data: Data, filename: String) throws -> [TextMacro] {
        let file = URL(fileURLWithPath: filename)
        let stem = file.deletingPathExtension().lastPathComponent
        var entries: [TextMacro]
        if file.pathExtension.lowercased() == "json" {
            let decoder = JSONDecoder()
            if let document = try? decoder.decode(Self.self, from: data) {
                entries = document.macros
            } else if let list = try? decoder.decode([TextMacro].self, from: data) {
                entries = list
            } else {
                entries = [try decoder.decode(TextMacro.self, from: data)]
            }
        } else {
            guard let text = String(data: data, encoding: .utf8) else { throw CocoaError(.fileReadInapplicableStringEncoding) }
            entries = [TextMacro(name: stem, text: text)]
        }
        guard !entries.isEmpty, entries.contains(where: { !$0.text.isEmpty }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        for i in entries.indices {
            if entries[i].name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                entries[i].name = entries.count > 1 ? "\(stem) \(i + 1)" : stem
            }
            entries[i].enabled = false
        }
        return entries
    }
}

import XCTest
@testable import F75

final class MacroTests: XCTestCase {
    func testShortcutNormalizationAndValidation() {
        XCTAssertEqual(MacroShortcut("Shift+Option+Control+8").string, "Control+Alt+Shift+8")
        XCTAssertEqual(MacroShortcut("Command+Shift+E").display, "⇧⌘E")
        XCTAssertEqual(MacroShortcut("Alt+Control+A").flags, MacroShortcut("Control+Option+A").flags)
        for shortcut in ["Command+A", "Control+Alt+F12", "Alt+Left", "Command+Shift+Space"] {
            XCTAssertTrue(MacroShortcut(shortcut).valid)
        }
        for shortcut in ["", "Shift+A", "Control+", "Q", "Command+Unknown", "Command+Bad+A"] {
            XCTAssertFalse(MacroShortcut(shortcut).valid)
        }
    }

    func testOnlyCompleteEnabledMacrosGetRegistered() {
        let first = TextMacro(shortcut: "Alt+Control+R", text: "Reply")
        let items = [
            first,
            TextMacro(shortcut: "Command+Shift+P", text: "Hi", enabled: false),
            TextMacro(shortcut: "Command+Shift+T"),
            TextMacro(shortcut: "Command+Shift+X", text: String(repeating: "x", count: 20_001)),
            TextMacro(shortcut: "Shift+1", text: "Bad shortcut")
        ]
        XCTAssertEqual(MacroStore.bindings(items), [first.id: "Control+Alt+R"])
    }

    func testDateExpansionUsesOneInstantAndPreservesUnknownTokens() {
        let date = Date(timeIntervalSince1970: 1_750_000_000)
        let day = date.formatted(date: .abbreviated, time: .omitted)
        let time = date.formatted(date: .omitted, time: .shortened)
        let macro = TextMacro(text: "{{date}} — {{time}}\n{{date}} {{unknown}}")
        XCTAssertEqual(macro.expanded(at: date), "\(day) — \(time)\n\(day) {{unknown}}")
    }

    func testPortableJSONAndPersistence() throws {
        let item = TextMacro(name: "Reply", shortcut: "Command+Shift+R", text: "Hello! 👋", pressEnter: true)
        let data = try MacroFile(macros: [item]).json()
        let restored = try JSONDecoder().decode(MacroFile.self, from: data)
        XCTAssertEqual(restored.f75Macros, 1)
        XCTAssertTrue(try XCTUnwrap(restored.macros.first).enabled)
        let imported = try XCTUnwrap(MacroFile.load(data, filename: "backup.json").first)
        XCTAssertNotEqual(imported.id, item.id)
        XCTAssertEqual(imported.text, item.text)
        XCTAssertEqual(imported.name, item.name)
        XCTAssertEqual(imported.shortcut, item.shortcut)
        XCTAssertTrue(imported.pressEnter)
        XCTAssertFalse(imported.enabled)
    }

    func testLegacyJSONAndTextImport() throws {
        let single = #"{"accelerator":"Control+Alt+P","text":"Hello","enabled":true}"#
        let item = try XCTUnwrap(MacroFile.load(Data(single.utf8), filename: "reply.json").first)
        XCTAssertEqual(item.name, "reply")
        XCTAssertEqual(item.shortcut, "Control+Alt+P")
        XCTAssertFalse(item.enabled)
        let multiple = try MacroFile.load(Data("[\(single),\(single)]".utf8), filename: "Template.JSON")
        XCTAssertEqual(multiple.map(\.name), ["Template 1", "Template 2"])
        XCTAssertNotEqual(multiple[0].id, multiple[1].id)
        let plain = "Aé\n世界\n"
        XCTAssertEqual(try MacroFile.load(Data(plain.utf8), filename: "t.txt").first?.text, plain)
    }

    func testBackupWithUnfinishedDraftStillImports() throws {
        let data = try MacroFile(macros: [TextMacro(), TextMacro(text: "Ready")]).json()
        let restored = try MacroFile.load(data, filename: "backup.json")
        XCTAssertEqual(restored.map(\.text), ["", "Ready"])
        XCTAssertTrue(restored.allSatisfy { !$0.enabled })
    }

    func testRejectsInvalidImports() {
        for value in ["", "{}", "[]", #"{"text":42}"#, #"{"macros":[]}"#] {
            XCTAssertThrowsError(try MacroFile.load(Data(value.utf8), filename: "input.json"))
        }
        XCTAssertThrowsError(try MacroFile.load(Data([0xff]), filename: "input.txt"))
        XCTAssertThrowsError(try MacroFile.load(Data(), filename: "empty.txt"))
    }

    func testEventChunksPreserveUnicode() {
        let text = String(repeating: "a", count: 19) + "🦋🙂\n中文" + String(repeating: "α", count: 60)
        let chunks = MacroTyping.chunks(text)
        XCTAssertTrue(chunks.allSatisfy { $0.count <= 20 })
        XCTAssertEqual(chunks.map { String(decoding: $0, as: UTF16.self) }.joined(), text)
    }
}

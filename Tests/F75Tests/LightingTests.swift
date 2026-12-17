import XCTest
@testable import F75

final class LightingTests: XCTestCase {
    func testSparsePhysicalLayout() {
        let keys = KeyboardArt.keys
        XCTAssertEqual(keys.count, 80)
        XCTAssertEqual(Set(keys.map(\.led)).count, 80)
        XCTAssertEqual(keys.first { $0.label == "Enter" }?.led, 81)
        XCTAssertEqual(keys.first { $0.label == "" }?.led, 35)
        let scene = LightScene(effect: .solid, brightness: 1, primary: 0x128dfe)
        let payload = LightScene.payload(scene.frame(seconds: 0))
        XCTAssertEqual(payload.count, 126)
        XCTAssertEqual(payload[0], [0x12, 0x8d, 0xfe])
        XCTAssertEqual(payload[6], [0, 0, 0])
        XCTAssertEqual(payload.filter { $0 != [0, 0, 0] }.count, 80)
    }

    func testLightingControls() {
        for effect in LightEffect.allCases {
            var scene = LightScene(effect: effect)
            let first = scene.frame(seconds: 0)
            let next = scene.frame(seconds: 0.6)
            if [.breathe, .spectrum, .wave, .wheel].contains(effect) {
                XCTAssertNotEqual(first, next)
            } else {
                XCTAssertEqual(first, next)
            }
            scene.brightness = 0
            XCTAssertTrue(scene.frame(seconds: 1, bands: [1]).allSatisfy { $0 == 0 })
        }
    }

    func testMusicRespondsToActualBandsAndSilence() {
        var scene = LightScene(effect: .music)
        for style in MusicStyle.allCases {
            scene.music = style
            XCTAssertTrue(scene.frame(seconds: 0).allSatisfy { $0 == 0 })
            let loud = scene.frame(seconds: 0, bands: [Double](repeating: 1, count: 16))
            XCTAssertEqual(loud.filter { $0 != 0 }.count, 80)
        }
    }

    @MainActor func testLocalPresetsAndNoAutomaticOutput() throws {
        let name = "LightingTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let model = LightingModel(defaults: defaults)
        model.scene.effect = .paint
        model.paint(0)
        model.addPreset("Mint")
        model.paint(1)
        let restored = LightingModel(defaults: defaults)
        XCTAssertEqual(restored.scene, model.scene)
        XCTAssertFalse(restored.isRunning)
        let preset = try XCTUnwrap(restored.presets.first)
        XCTAssertNotEqual(preset.scene.painted[1], model.scene.painted[1])
        XCTAssertEqual(preset.scene.painted[0], model.scene.primary)
        restored.deletePreset(preset.id)
        XCTAssertTrue(LightingModel(defaults: defaults).presets.isEmpty)
    }
}

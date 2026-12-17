import XCTest
@testable import F75

final class ImprovementsTests: XCTestCase {
    func testOnlyWirelessBatteryLevelsAreLogged() {
        for value in [Reading.checking, .noReply, .permission, .wired, .pluggedIn, .offline,
                      .bluetoothUnavailable, .level(101, .receiver), .level(-1, .bluetooth)] {
            XCTAssertNil(BatterySample(value, at: Date()))
        }
        XCTAssertEqual(BatterySample(.level(0, .bluetooth), at: Date())?.level, 0)
    }

    func testHistorySamplingAndGaps() throws {
        let now = Date()
        var log = BatteryLog()
        func append(_ seconds: Double, _ value: Int, _ link: Connection = .receiver) throws {
            log.record(try XCTUnwrap(BatterySample(.level(value, link), at: now.addingTimeInterval(seconds))))
        }
        try append(0, 100)
        try append(120, 100)
        try append(610, 100)
        try append(720, 99)
        try append(900, 98, .bluetooth)
        try append(3000, 97, .bluetooth)
        XCTAssertEqual(log.segments(since: now).map { $0.map(\.level) }, [[100,100,99],[98],[97]])
        try append(BatteryLog.week + 800, 55)
        XCTAssertEqual(log.samples.map(\.level), [98,97,55])
    }

    func testAlertWaitsForRecovery() {
        var rule = LowBatteryRule()
        XCTAssertFalse(rule.shouldNotify(level: 98, threshold: 20))
        XCTAssertTrue(rule.shouldNotify(level: 20, threshold: 20))
        XCTAssertFalse(rule.shouldNotify(level: 17, threshold: 20))
        XCTAssertFalse(rule.shouldNotify(level: 21, threshold: 20))
        XCTAssertFalse(rule.shouldNotify(level: 19, threshold: 20))
        XCTAssertFalse(rule.shouldNotify(level: 25, threshold: 20))
        XCTAssertTrue(rule.shouldNotify(level: 10, threshold: 20))
        XCTAssertFalse(rule.shouldNotify(level: 0, threshold: 0))
    }

    @MainActor func testOptInHistoryAndDeletion() async throws {
        let name = "F75.Tests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = BatteryStore(defaults: defaults)
        let level = Reading.level(74,.bluetooth)
        store.receive(level)
        store.receive(.noReply)
        XCTAssertEqual(store.last?.level, 74)
        XCTAssertTrue(store.log.samples.isEmpty)
        XCTAssertNil(BatteryStore(defaults: defaults).last)
        store.setTracking(true, current: level, checked: Date())
        XCTAssertEqual(BatteryStore(defaults: defaults).log.samples.first?.level, 74)
        store.setTracking(false, current: level, checked: nil)
        XCTAssertTrue(BatteryStore(defaults: defaults).log.samples.isEmpty)
        XCTAssertNil(defaults.object(forKey: "battery.samples"))
    }

    @MainActor func testPaintHistoryAndFill() async throws {
        let name = "F75.Tests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let model = LightingModel(defaults: defaults)
        let before = model.scene.painted
        model.paint(0)
        model.paint(2)
        model.finishStroke()
        let painted = model.scene.painted
        XCTAssertNotEqual(before, painted)
        model.undoPaint()
        XCTAssertEqual(model.scene.painted, before)
        model.redoPaint()
        XCTAssertEqual(model.scene.painted, painted)
        model.fill(0)
        XCTAssertTrue(model.scene.painted.allSatisfy { $0 == 0 })
        model.undoPaint()
        XCTAssertEqual(model.scene.painted, painted)
        model.fill(0x22)
        XCTAssertFalse(model.canRedoPaint)
    }

    func testLightingAvailability() {
        XCTAssertTrue(Reading.level(60, .receiver).canControlLighting)
        XCTAssertTrue(Reading.wired.canControlLighting)
        XCTAssertFalse(Reading.level(55,.bluetooth).canControlLighting)
        XCTAssertFalse(Reading.offline.canControlLighting)
        XCTAssertFalse(Reading.permission.canControlLighting)
    }
}

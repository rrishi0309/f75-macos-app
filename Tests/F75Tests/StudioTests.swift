import XCTest
@testable import F75

final class StudioTests: XCTestCase {
    @MainActor func testIdle() async {
        XCTAssertFalse(Studio.shouldDim(timeout: 60, elapsed: 59.9, asleep: false))
        XCTAssertTrue(Studio.shouldDim(timeout: 60, elapsed: 60, asleep: false))
        XCTAssertFalse(Studio.shouldDim(timeout: 0, elapsed: 9000, asleep: false))
        XCTAssertTrue(Studio.shouldDim(timeout: 0, elapsed: 1, asleep: true))
        XCTAssertEqual(durationLabel(60), "1 minute")
        XCTAssertEqual(durationLabel(90), "90 seconds")
    }

    func testSpectrumDistinguishesLowAndHighNotes() {
        let analyzer = Spectrum()
        XCTAssertEqual(analyzer.analyze(Array(repeating: 0, count: Spectrum.size)), Array(repeating: 0, count: 16))
        for (note, band) in [(100.0, 3), (8000.0, 14)] {
            let audio = (0..<Spectrum.size).map { Float(0.2 * sin(Double($0) * 2 * .pi * note / 48000)) }
            let values = analyzer.analyze(audio)
            XCTAssertEqual(values.firstIndex(of: values.max()!), band)
        }
    }

    func testRadioPageValidation() throws {
        var page = [UInt8](repeating: 0, count: 128)
        page[9] = 1
        page[10] = 18
        page[24] = 2
        page[68] = 7
        page[69] = 0x37
        page[126...127] = [0x5a, 0xa5]
        var packets: [[UInt8]] = []
        for i in 0..<10 {
            let part = page.dropFirst(14 * i).prefix(14)
            var frame: [UInt8] = [0x13, 0x44, 10, UInt8(i), UInt8(part.count)]
            frame += part
            frame += Array(repeating: 0, count: 14 - part.count)
            frame.append(frame.reduce(0, &+))
            packets.append(frame)
        }
        let parsed = try LightingReports.radioPage(packets)
        XCTAssertEqual(parsed, page)
        var original = try BoardSettings(page: parsed, model: 0xcd)
        XCTAssertEqual(original.sleepSeconds, 60)
        original.selectEffect(6)
        let changed = try original.patched(page: page, model: 0xcd)
        XCTAssertEqual(page.indices.filter { page[$0] != changed[$0] }, [9,10])
        var unsupported = try BoardSettings(page: parsed, model: 0xc6)
        unsupported.selectEffect(6)
        XCTAssertThrowsError(try unsupported.patched(page: page, model: 0xc6))
        XCTAssertThrowsError(try LightingReports.radioPage(Array(packets.reversed())))
        XCTAssertThrowsError(try LightingReports.radioPage(Array(packets.dropFirst())))
        packets[0][8] ^= 0x40
        XCTAssertThrowsError(try LightingReports.radioPage(packets))
    }
}

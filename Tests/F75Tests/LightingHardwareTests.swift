import XCTest
@testable import F75

final class LightingHardwareTests: XCTestCase {
    private let black = Array(repeating: [UInt8](repeating: 0, count: 3), count: 126)

    func testReceiverModelIdentification() throws {
        // Captured from the user's 3554:fa09 receiver using the read-only 0x05 query.
        var reply: [UInt8] = [0x13, 5, 1, 0, 10, 3, 0, 0, 0, 0, 0xcd, 1, 0, 0, 0, 0, 0, 0, 0, 0xf4]
        XCTAssertEqual(try LightingReports.receiverID(reply), 0xcd)
        XCTAssertThrowsError(try LightingReports.receiverID(Array(reply.dropLast())))
        reply[10] = 0xc6
        XCTAssertThrowsError(try LightingReports.receiverID(reply))
        reply[19] = reply.prefix(19).reduce(0, &+)
        XCTAssertEqual(try LightingReports.receiverID(reply), 0xc6)
        for offset in [1, 2, 3, 4, 5, 9, 10] {
            var other = reply
            other[offset] = 0xff
            other[19] = other.prefix(19).reduce(0, &+)
            XCTAssertThrowsError(try LightingReports.receiverID(other))
        }
    }

    func testUSBFrameAndSettingsHeaders() throws {
        var colors = black
        colors[0] = [1, 2, 3]
        colors[125] = [30, 20, 10]
        let bytes = try LightingReports.usb(colors)
        XCTAssertEqual(bytes.count, 520)
        XCTAssertEqual(Array(bytes.prefix(11)), [6, 8, 0, 0, 1, 0, 0x7a, 1, 1, 2, 3])
        XCTAssertEqual(Array(bytes[383...385]), [30, 20, 10])
        XCTAssertTrue(bytes.dropFirst(386).allSatisfy { $0 == 0 })
        let read = LightingReports.feature(0x84, readLength: 128)
        XCTAssertEqual(Array(read.prefix(8)), [6, 0x84, 0, 0, 1, 0, 128, 0])
        let write = LightingReports.feature(4, payload: page)
        XCTAssertEqual(Array(write.prefix(8)), [6, 4, 0, 0, 1, 0, 128, 0])
        XCTAssertEqual(Array(write[8..<136]), page)
        XCTAssertThrowsError(try LightingReports.usb([]))
        colors[11] = [1]
        XCTAssertThrowsError(try LightingReports.radio(colors))
    }

    private func decode(_ colors: [[UInt8]]) throws -> [Int: [UInt8]] {
        let packets = try LightingReports.radio(colors)
        XCTAssertTrue((1...8).contains(packets.count))
        var payload = [UInt8]()
        for (index, packet) in packets.enumerated() {
            XCTAssertEqual(packet.count, 20)
            XCTAssertEqual(Array(packet.prefix(4)), [0x13, 0x88, UInt8(packets.count), UInt8(index)])
            XCTAssertEqual(packet[19], packet.prefix(19).reduce(0, &+))
            let count = Int(packet[4]) - 16
            XCTAssertTrue((1...14).contains(count))
            payload += packet[5..<(5 + count)]
        }
        var result = [Int: [UInt8]]()
        while !payload.isEmpty {
            let count = Int(try XCTUnwrap(payload.dropFirst(3).first))
            XCTAssertGreaterThan(count, 0)
            guard payload.count >= 4 + count else { XCTFail("Incomplete group"); break }
            for index in payload[4..<(4 + count)] {
                XCTAssertNil(result[Int(index)])
                result[Int(index)] = Array(payload.prefix(3))
            }
            payload.removeFirst(4 + count)
        }
        XCTAssertEqual(result.count, 80)
        XCTAssertEqual(Set(result.keys), Set(KeyboardArt.keys.map(\.led)))
        return result
    }

    func testFullBlackoutAndSparseFrame() throws {
        XCTAssertTrue(try decode(black).values.allSatisfy { $0 == [0, 0, 0] })
        var sparse = black
        sparse[0] = [1, 2, 3]
        sparse[95] = [255, 0, 50]
        for (led, color) in try decode(sparse) { XCTAssertEqual(color, sparse[led]) }
    }

    func testGradientNeverTruncatesOrTintsDarkKeys() throws {
        var gradient = black
        for i in gradient.indices where !i.isMultiple(of: 5) {
            gradient[i] = [UInt8(i), UInt8(255 - i), UInt8(i * 2)]
        }
        for (led, color) in try decode(gradient) where led.isMultiple(of: 5) {
            XCTAssertEqual(color, [0, 0, 0])
        }
    }

    private var page: [UInt8] {
        var bytes = [UInt8](repeating: 0x42, count: 128)
        bytes[9] = 0
        bytes[10] = 1
        bytes[24] = 10
        bytes[58...61] = [9, 0x40, 8, 0x37]
        bytes[126...127] = [0x5a, 0xa5]
        return bytes
    }

    func testSettingsPreserveUnrelatedFields() throws {
        var settings = try BoardSettings(page: page, model: 0xcd)
        XCTAssertEqual(settings.sleepSeconds, 300)
        XCTAssertEqual(try settings.patched(page: page, model: 0xcd), page)
        settings.selectEffect(2)
        XCTAssertEqual([settings.brightness, settings.speed, settings.color], [8, 3, 7])
        settings.brightness = 3
        settings.speed = 2
        settings.color = 1
        settings.sleepSeconds = 90
        var expected = page
        expected[10] = 2
        expected[24] = 3
        expected[60...61] = [3, 0x21]
        XCTAssertEqual(try settings.patched(page: page, model: 0xcd), expected)
    }

    func testRejectsStaleUnknownAndInvalidSettings() throws {
        var other = page
        other[38] = 0
        let settings = try BoardSettings(page: page, model: 0xcd)
        XCTAssertThrowsError(try settings.patched(page: other, model: 0xcd))
        XCTAssertThrowsError(try settings.patched(page: page, model: 0xc6))
        XCTAssertThrowsError(try BoardSettings(page: page, model: 0xa4))
        XCTAssertThrowsError(try BoardSettings(page: [], model: 0xcd))
        other[126] = 0
        XCTAssertThrowsError(try BoardSettings(page: other, model: 0xcd))
        for field in [\BoardSettings.speed, \.color, \.sleepSeconds, \.brightness, \.effect] {
            for value in [-1, Int.max] {
                var invalid = settings
                invalid[keyPath: field] = value
                XCTAssertThrowsError(try invalid.patched(page: page, model: 0xcd))
            }
        }
    }

    func testSleepOnlyPreservesCustomLighting() throws {
        var custom = page
        custom[9] = 1
        custom[10] = 21
        var settings = try BoardSettings(page: custom, model: 0xc6)
        settings.sleepSeconds = 0
        var expected = custom
        expected[24] = 0
        XCTAssertEqual(try settings.patched(page: custom, model: 0xc6), expected)
        settings.selectEffect(0)
        expected[9] = 0
        expected[10] = 0
        XCTAssertEqual(try settings.patched(page: custom, model: 0xc6), expected)
    }
}

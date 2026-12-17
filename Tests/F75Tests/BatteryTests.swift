import XCTest
@testable import F75

final class BatteryTests: XCTestCase {
    // Observed on the F75 with a 3554:fa09 receiver.
    let reply: [UInt8] = [0x13, 0x4a, 1, 0, 2, 100, 1] + Array(repeating: 0, count: 12) + [0xc5]

    func testReceiverExchange() {
        XCTAssertEqual(Receiver.query, [0x13, 0x4a] + Array(repeating: 0, count: 17) + [0x5d])
        XCTAssertEqual(Receiver.parse(reply), .level(100, .receiver))
        XCTAssertNil(Receiver.parse(Receiver.query))
    }

    func testReceiverRejectsMalformedReports() {
        XCTAssertNil(Receiver.parse([]))
        XCTAssertNil(Receiver.parse(Array(reply.dropLast())))
        XCTAssertNil(Receiver.parse(reply + [0]))
        var corrupted = reply
        corrupted[5] = 99
        XCTAssertNil(Receiver.parse(corrupted))
        for (index, value) in [(0, 9), (1, 10), (1, 0xca), (2, 0x81), (5, 101), (5, 0)] {
            var frame = reply
            frame[index] = UInt8(value)
            frame[19] = frame.dropLast().reduce(0, &+)
            XCTAssertNil(Receiver.parse(frame))
        }
    }

    func testReceiverDoesNotClaimFullChargeWhenPluggedIn() {
        var frame = reply
        frame[6] = 0x10
        frame[19] = frame.dropLast().reduce(0, &+)
        XCTAssertEqual(Receiver.parse(frame), .pluggedIn)
        XCTAssertNil(Reading.pluggedIn.percent)
    }

    func testLowBatteryAndWrappingChecksum() {
        var frame = reply
        frame[5] = 3
        frame[7] = 0xff
        frame[19] = frame.dropLast().reduce(0, &+)
        XCTAssertEqual(Receiver.parse(frame), .level(3, .receiver))
    }

    func testAccessoryList() {
        let list = """
        Now drawing from 'AC Power'
         -InternalBattery-0 (id=123)\t85%; charged; 0:00 remaining present: true
         -AULA-F75 5.0 KB  (id=456)\t100%;
        """
        XCTAssertEqual(BluetoothReader.accessoryLevel(list), 100)
        XCTAssertEqual(BluetoothReader.accessoryLevel(" -AULA F75 (id=1)\t0%;"), 0)
        XCTAssertNil(BluetoothReader.accessoryLevel(" -AULA F75 (id=1)\t101%;"))
        XCTAssertNil(BluetoothReader.accessoryLevel(" -AULA F75 (id=1)\tunknown;"))
    }

    func testIdentity() {
        for name in ["AULA-F75 5.0 KB ", "aula f75", "AULA-F75 3.0 KB", "EPOMAKER AULA F75"] {
            XCTAssertTrue(BluetoothReader.matches(name))
        }
        for name in ["AULA F75 MAX", "AULA F750", "AULA-F75 Pro", "Other keyboard", "F75"] {
            XCTAssertFalse(BluetoothReader.matches(name))
            XCTAssertNil(BluetoothReader.accessoryLevel(" -\(name) (id=1)\t88%;"))
        }
    }

    func testProfilerUsesConnectedKeyboardOnly() {
        let devices = """
        {"SPBluetoothDataType":[{"device_not_connected":[{"AULA-F75 5.0 KB ":{"device_batteryLevelMain":"100%"}}],
        "device_connected":[{"Mouse":{"device_batteryLevelMain":"4%"}},{"AULA-F75 5.0 KB ":{"device_batteryLevelMain":"83%"}}]}]}
        """
        XCTAssertEqual(BluetoothReader.profilerLevel(Data(devices.utf8)), 83)
        let missing = devices.replacingOccurrences(of: "83%", with: "n/a")
        XCTAssertNil(BluetoothReader.profilerLevel(Data(missing.utf8)))
        XCTAssertNil(BluetoothReader.profilerLevel(Data()))
    }

    func testNoPlaceholderPercentages() {
        for state in [Reading.offline, .noReply, .permission, .busy, .bluetoothUnavailable, .multiple, .checking] {
            XCTAssertNil(state.percent)
        }
    }
}

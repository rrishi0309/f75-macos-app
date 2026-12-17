import Foundation
import IOKit.hid

enum Connection: String, Codable {
    case bluetooth = "Bluetooth"
    case receiver = "2.4 GHz"
    case usb = "USB-C"
}

enum Reading: Equatable {
    case level(Int, Connection)
    case pluggedIn, wired, checking, offline, busy, noReply, permission, multiple, bluetoothUnavailable

    static func current() -> Reading {
        if BluetoothReader.isConnected() {
            guard let value = BluetoothReader.readLevel() else { return .bluetoothUnavailable }
            return .level(value, .bluetooth)
        }
        let manager = IOHIDManagerCreate(nil, 0)
        let cable: [String: Any] = ["Transport": "USB", "VendorID": 0x258a, "ProductID": 0x010c]
        IOHIDManagerSetDeviceMatching(manager, cable as CFDictionary)
        if let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>,
           devices.contains(where: { IOHIDDeviceGetProperty($0, "MaxFeatureReportSize" as CFString) as? Int == 520 }) {
            return .wired
        }
        return Receiver.read()
    }

    var connection: Connection? {
        switch self {
        case let .level(_, source): return source
        case .wired: return .usb
        case .pluggedIn: return .receiver
        case .bluetoothUnavailable: return .bluetooth
        default: return nil
        }
    }

    var canControlLighting: Bool { connection == .receiver || connection == .usb }

    var transportHint: String? {
        if connection == .bluetooth { return "Bluetooth supports battery and macros. Switch to 2.4 GHz or USB-C for lighting." }
        return canControlLighting ? nil : detail
    }

    var percent: Int? {
        if case let .level(value, _) = self { return value }
        return nil
    }

    var title: String {
        switch self {
        case let .level(value, _): return "\(value)%"
        case .wired: return "Wired mode"
        case .pluggedIn: return "Plugged in"
        case .checking: return "Checking battery…"
        case .offline: return "Keyboard offline"
        case .busy: return "Receiver unavailable"
        case .noReply: return "No reply from keyboard"
        case .permission: return "Receiver access needed"
        case .multiple: return "Multiple receivers"
        case .bluetoothUnavailable: return "Waiting for a level"
        }
    }

    var detail: String {
        switch self {
        case .level: return "Battery"
        case .wired: return "Use Keyboard controls to save effects and sleep settings. Battery readings resume in wireless mode."
        case .pluggedIn: return "Unplug the charging cable to check the battery level."
        case .checking: return "Looking for your F75 on Bluetooth or 2.4 GHz."
        case .offline: return "Connect via Bluetooth or plug in your 2.4 GHz receiver."
        case .busy: return "Close other keyboard utilities and refresh, or reconnect the receiver."
        case .noReply: return "Wake the F75 with a key and refresh. Check that the switch is set to 2.4 GHz."
        case .permission: return "Allow F75 in Input Monitoring. Already on? Remove the old entry, add this app again, then quit and reopen F75."
        case .multiple: return "Leave only the F75 receiver connected and refresh."
        case .bluetoothUnavailable: return "macOS hasn’t reported a battery level yet. Press Fn + B to check it on the keyboard."
        }
    }
}

import Foundation

enum Connection: String {
    case bluetooth = "Bluetooth"
    case receiver = "2.4 GHz"
}

enum Reading: Equatable {
    case level(Int, Connection)
    case pluggedIn, checking, offline, busy, noReply, permission, multiple, bluetoothUnavailable

    static func current() -> Reading {
        if BluetoothReader.isConnected() {
            guard let value = BluetoothReader.readLevel() else { return .bluetoothUnavailable }
            return .level(value, .bluetooth)
        }
        return Receiver.read()
    }

    var connection: Connection? {
        switch self {
        case let .level(_, source): return source
        case .pluggedIn: return .receiver
        case .bluetoothUnavailable: return .bluetooth
        default: return nil
        }
    }

    var percent: Int? {
        if case let .level(value, _) = self { return value }
        return nil
    }

    var title: String {
        switch self {
        case let .level(value, _): return "\(value)%"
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
        case .pluggedIn: return "Unplug the charging cable to check the battery level."
        case .checking: return "Looking for your F75 on Bluetooth or 2.4 GHz."
        case .offline: return "Connect via Bluetooth or plug in your 2.4 GHz receiver."
        case .busy: return "Close other keyboard utilities and refresh, or reconnect the receiver."
        case .noReply: return "Wake the F75 with a key and refresh. Check that the switch is set to 2.4 GHz."
        case .permission: return "macOS protects the receiver as a keyboard. Allow F75 in Input Monitoring, then reopen the app."
        case .multiple: return "Leave only the F75 receiver connected and refresh."
        case .bluetoothUnavailable: return "macOS hasn’t reported a battery level yet. Press Fn + B to check it on the keyboard."
        }
    }
}

import Foundation
import IOKit

enum BluetoothReader {
    static func matches(_ name: String) -> Bool {
        name.range(of: #"^\s*(?:EPOMAKER[ -]+)?AULA[ _-]*F75(?:[ _-]+(?:BT[ ]*)?[35]\.0)?(?:[ _-]+KB)?\s*$"#,
                   options: [.regularExpression, .caseInsensitive]) != nil
    }

    // Verify the live transport first. Paired-device lists can retain stale percentages.
    static func isConnected() -> Bool {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDDevice"),
                                           &iterator) == KERN_SUCCESS else { return false }
        defer { IOObjectRelease(iterator) }
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            func property(_ key: String) -> String? {
                IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0)?.takeRetainedValue() as? String
            }
            if property("Transport")?.hasPrefix("Bluetooth") == true,
               let name = property("Product"), matches(name) { return true }
        }
        return false
    }

    static func readLevel() -> Int? {
        if let data = run("/usr/bin/pmset", ["-g", "accps"]),
           let level = accessoryLevel(String(decoding: data, as: UTF8.self)) { return level }
        guard let data = run("/usr/sbin/system_profiler", ["-json", "SPBluetoothDataType"]) else { return nil }
        return profilerLevel(data)
    }

    static func accessoryLevel(_ text: String) -> Int? {
        for line in text.components(separatedBy: .newlines) {
            let entry = line.trimmingCharacters(in: .whitespaces)
            guard entry.hasPrefix("-"), let id = entry.range(of: " (id="),
                  matches(String(entry.dropFirst().prefix(upTo: id.lowerBound))),
                  let end = entry[id.upperBound...].firstIndex(of: ")") else { continue }
            let tail = entry[entry.index(after: end)...].prefix { $0 != ";" }
            if let value = percentage(String(tail)) { return value }
        }
        return nil
    }

    static func profilerLevel(_ data: Data) -> Int? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let controllers = root["SPBluetoothDataType"] as? [[String: Any]] else { return nil }
        for controller in controllers {
            let devices = controller["device_connected"] as? [[String: [String: Any]]] ?? []
            for device in devices {
                for (name, fields) in device where matches(name) {
                    if let text = fields["device_batteryLevelMain"] as? String,
                       let value = percentage(text) { return value }
                }
            }
        }
        return nil
    }

    private static func percentage(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.last == "%", let value = Int(trimmed.dropLast()), (0...100).contains(value) else { return nil }
        return value
    }

    private static func run(_ path: String, _ arguments: [String]) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        DispatchQueue.global().asyncAfter(deadline: .now() + 5) {
            if process.isRunning { process.terminate() }
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }
}

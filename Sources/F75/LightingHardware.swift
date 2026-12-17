import Foundation
import IOKit.hid

enum LightingLink: Sendable { case usb, receiver }

private enum LightingError: String, LocalizedError {
    case disconnected = "Connect the F75 by USB-C or its 2.4 GHz receiver."
    case cable = "Connect the F75 by USB-C and switch it to wired mode."
    case ambiguous = "Disconnect extra keyboards or receivers and try again."
    case identity = "Couldn’t verify the F75. Wake the keyboard and try again."
    case access = "Couldn’t access the keyboard. Close other keyboard utilities and check Input Monitoring."
    case transfer = "The keyboard stopped responding. Check the connection and try again."
    case frame = "Expected 126 RGB values for this keyboard."
    case page = "The keyboard returned incomplete or unfamiliar settings. Nothing was written."
    case invalid = "Choose a supported effect, level, color and sleep timer."
    case stale = "Keyboard settings changed. Read them again before applying."
    case verify = "Couldn’t verify the change. Read the keyboard again. A backup is in the Backups folder."

    var errorDescription: String? { rawValue }
}

// Protocol references: Itzadetunji/aula-f75-mac-driver, yhuikzdtguioaert/AulaSofwareLinux
// (model bytes and feature reports), RustamSheoran/aula-f75 (radio LED groups).
struct BoardSettings: Equatable, Sendable {
    static let effectNames = [
        0: "Off", 1: "Fixed on", 2: "Breathing", 3: "Rainbow", 4: "Flash away",
        5: "Raindrops", 6: "Rainbow wheel", 7: "Ripples", 8: "Twinkling stars", 10: "Snake",
        11: "Neon stream", 12: "Reactive", 13: "Sine wave", 15: "Windmill",
        16: "Color waterfall", 17: "Blossom"
    ]
    static let colorNames = [0: "Red", 1: "Green", 2: "Blue", 3: "Yellow",
                             4: "Magenta", 5: "Cyan", 6: "White", 7: "Multicolor"]
    static let sleepOptions = [0, 60, 90, 120, 180, 240, 300, 600, 900, 1200]
    static let backupDirectory = URL.applicationSupportDirectory.appending(path: "F75/Backups")

    private let original: [UInt8]
    private let model: UInt8
    var supportsWheel: Bool { model == 0xcd }
    var canEditEffect: Bool { Self.effectNames[effect] != nil && (effect != 6 || supportsWheel) }
    var modeDescription: String {
        if original[9] == 1 { return "Custom lighting · Mode \(original[10])" }
        return (Self.effectNames[Int(original[10])] ?? "Built-in effect") + " · Mode \(original[10])"
    }
    var effect: Int
    var brightness = 0
    var speed = 0
    var color = 0
    var sleepSeconds: Int

    init(page: [UInt8], model: UInt8) throws {
        guard [0xcd, 0xc6].contains(model), page.count == 128,
              page.suffix(2).elementsEqual([0x5a, 0xa5]), page[9] <= 1,
              page[10] <= 21 else { throw LightingError.page }
        self.model = model
        original = page
        sleepSeconds = Int(page[24]) * 30
        effect = Int(page[10])
        selectEffect(effect)
    }

    mutating func selectEffect(_ id: Int) {
        effect = id
        guard id != 0, canEditEffect else {
            brightness = 0
            speed = 0
            color = 0
            return
        }
        let offset = 58 + 2 * (id - 1)
        brightness = Int(original[offset])
        speed = Int(original[offset + 1] >> 4)
        color = Int(original[offset + 1] & 15)
    }

    // Construct from a fresh, matching snapshot. Only named fields can change.
    func patched(page: [UInt8], model: UInt8) throws -> [UInt8] {
        guard page == original, self.model == model else { throw LightingError.stale }
        var next = page
        if sleepSeconds != Int(page[24]) * 30 {
            guard Self.sleepOptions.contains(sleepSeconds) else { throw LightingError.invalid }
            next[24] = UInt8(sleepSeconds / 30)
        }
        let old = try BoardSettings(page: page, model: model)
        if effect == old.effect, brightness == old.brightness, speed == old.speed, color == old.color {
            return next
        }
        guard canEditEffect, (0...9).contains(brightness),
              (0...4).contains(speed), Self.colorNames[color] != nil else { throw LightingError.invalid }
        next[9] = 0
        next[10] = UInt8(effect)
        if effect != 0 {
            let offset = 58 + 2 * (effect - 1)
            next[offset] = UInt8(brightness)
            next[offset + 1] = UInt8(speed << 4 | color)
        }
        return next
    }
}

enum LightingReports {
    static func modelID(_ bytes: ArraySlice<UInt8>) throws -> UInt8 {
        guard bytes.count == 6, bytes.starts(with: [3, 0, 0, 0, 0]),
              let model = bytes.last, model == 0xcd || model == 0xc6 else { throw LightingError.identity }
        return model
    }

    static func receiverID(_ bytes: [UInt8]) throws -> UInt8 {
        guard bytes.count == 20, bytes.starts(with: [0x13, 5, 1, 0]),
              (6...14).contains(bytes[4] & 15), bytes[19] == bytes.prefix(19).reduce(0, &+)
        else { throw LightingError.identity }
        return try modelID(bytes[5..<11])
    }

    static func radioPage(_ packets: [[UInt8]]) throws -> [UInt8] {
        guard packets.count == 10 else { throw LightingError.page }
        var result = [UInt8]()
        for (index, frame) in packets.enumerated() {
            let count = index == 9 ? 2 : 14
            guard frame.count == 20, frame.starts(with: [0x13, 0x44, 10, UInt8(index), UInt8(count)]),
                  frame[19] == frame.prefix(19).reduce(0, &+) else { throw LightingError.page }
            result.append(contentsOf: frame[5..<(5 + count)])
        }
        guard result.suffix(2).elementsEqual([0x5a, 0xa5]) else { throw LightingError.page }
        return result
    }

    static func usb(_ colors: [[UInt8]]) throws -> [UInt8] {
        try validate(colors)
        return feature(0x08, payload: colors.flatMap { $0 })
    }

    static func feature(_ command: UInt8, payload: [UInt8] = [], readLength: Int = 0) -> [UInt8] {
        let length = payload.isEmpty ? readLength : payload.count
        var bytes = [UInt8](repeating: 0, count: 520)
        bytes[0] = 6
        bytes[1] = command
        bytes[2] = command == 0x82 ? 1 : 0
        bytes[4] = 1
        bytes[6] = UInt8(truncatingIfNeeded: length)
        bytes[7] = UInt8(length >> 8)
        bytes.replaceSubrange(8..<(8 + payload.count), with: payload)
        return bytes
    }

    private static func validate(_ colors: [[UInt8]]) throws {
        guard colors.count == 126, colors.allSatisfy({ $0.count == 3 }) else { throw LightingError.frame }
    }

    // Each group costs four header bytes plus one address per lit key. Split
    // the widest RGB range until the palette fills the radio budget. Never
    // truncate a group, which would leave its count larger than its contents.
    static func radio(_ colors: [[UInt8]]) throws -> [[UInt8]] {
        try validate(colors)
        let slots = KeyboardArt.keys.map(\.led)
        let dark = slots.filter { colors[$0] == [0, 0, 0] }
        let lit = slots.filter { colors[$0] != [0, 0, 0] }
        var groups = lit.isEmpty ? [] : [lit]
        let budget = (8 * 14 - slots.count) / 4 - (dark.isEmpty ? 0 : 1)
        guard budget > 0 else { throw LightingError.frame }
        while groups.count < budget {
            var span = 0, best = 0, channel = 0, midpoint = 0
            for (index, leds) in groups.enumerated() {
                for component in 0..<3 {
                    let values = leds.map { Int(colors[$0][component]) }
                    guard let low = values.min(), let high = values.max(), high - low > span else { continue }
                    span = high - low
                    best = index
                    channel = component
                    midpoint = (low + high) / 2
                }
            }
            if span == 0 { break }
            let leds = groups.remove(at: best)
            groups.append(leds.filter { colors[$0][channel] <= midpoint })
            groups.append(leds.filter { colors[$0][channel] > midpoint })
        }
        if !dark.isEmpty { groups.append(dark) }
        var stream = [UInt8]()
        for leds in groups {
            for component in 0..<3 {
                let sum = leds.reduce(0) { $0 + Int(colors[$1][component]) }
                stream.append(UInt8((sum + leds.count / 2) / leds.count))
            }
            stream.append(UInt8(leds.count))
            stream.append(contentsOf: leds.map(UInt8.init))
        }
        let count = (stream.count + 13) / 14
        return (0..<count).map { index in
            let part = stream.dropFirst(index * 14).prefix(14)
            var packet: [UInt8] = [0x13, 0x88, UInt8(count), UInt8(index), 0x10 + UInt8(part.count)]
            packet.append(contentsOf: part)
            packet.append(contentsOf: repeatElement(0, count: 14 - part.count))
            packet.append(packet.reduce(0, &+))
            return packet
        }
    }
}

// All calls are serialized by LightingHardware. A stream keeps its verified
// handle until stop or I/O failure. A settings transaction always reopens USB.
private final class LightingConnection {
    let link: LightingLink
    private let device: IOHIDDevice
    private(set) var model: UInt8 = 0

    init(cableOnly: Bool = false) throws {
        let manager = IOHIDManagerCreate(nil, 0)
        let cable: [String: Any] = ["Transport": "USB", "VendorID": 0x258a, "ProductID": 0x010c]
        let radio: [String: Any] = ["Transport": "USB", "VendorID": 0x3554, "ProductID": 0xfa09,
                                    "PrimaryUsagePage": 0xff02, "PrimaryUsage": 2]
        IOHIDManagerSetDeviceMatchingMultiple(manager, (cableOnly ? [cable] : [cable, radio]) as CFArray)
        let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
        func property(_ device: IOHIDDevice, _ key: String) -> Int {
            IOHIDDeviceGetProperty(device, key as CFString) as? Int ?? 0
        }
        let wired = devices.filter {
            property($0, "VendorID") == 0x258a && property($0, "MaxFeatureReportSize") == 520
        }
        let receivers = devices.filter {
            property($0, "VendorID") == 0x3554 && property($0, "MaxOutputReportSize") >= 20
        }
        let candidates = wired.isEmpty ? receivers : wired
        guard let selected = candidates.first else {
            throw cableOnly ? LightingError.cable : LightingError.disconnected
        }
        guard candidates.count == 1 else { throw LightingError.ambiguous }
        device = selected
        link = wired.isEmpty ? .receiver : .usb
        guard IOHIDDeviceOpen(device, 0) == kIOReturnSuccess else { throw LightingError.access }
        if link == .usb {
            let identity = try request(command: 0x82, length: 6)
            model = try LightingReports.modelID(identity[...])
        } else {
            model = try LightingReports.receiverID(receiverRead(5).first ?? [])
        }
    }

    deinit { IOHIDDeviceClose(device, 0) }

    private final class Reply {
        let command: UInt8
        var packets: [[UInt8]] = []
        init(_ command: UInt8) { self.command = command }
    }

    private func receiverRead(_ command: UInt8) throws -> [[UInt8]] {
        guard command == 5 || command == 0x44 else { throw LightingError.invalid }
        Receiver.transaction.lock()
        defer { Receiver.transaction.unlock() }
        let reply = Reply(command)
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
        let loop = CFRunLoopGetCurrent()!
        let mode = CFRunLoopMode.defaultMode.rawValue
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, { context, status, _, _, id, bytes, size in
            guard status == kIOReturnSuccess, id == 0x13, size == 20, let context else { return }
            let collector = Unmanaged<Reply>.fromOpaque(context).takeUnretainedValue()
            guard bytes[1] == collector.command, collector.packets.count < 10 else { return }
            collector.packets.append(Array(UnsafeBufferPointer(start: bytes, count: size)))
        }, Unmanaged.passUnretained(reply).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, loop, mode)
        defer {
            IOHIDDeviceUnscheduleFromRunLoop(device, loop, mode)
            IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, nil, nil)
            buffer.deallocate()
            withExtendedLifetime(reply) {}
        }
        let query: [UInt8] = [0x13, command, 1] + Array(repeating: 0, count: 16) + [0x14 + command]
        try sendReport(query)
        let limit = ProcessInfo.processInfo.systemUptime + 1.25
        while reply.packets.count < (command == 5 ? 1 : 10) && ProcessInfo.processInfo.systemUptime < limit {
            CFRunLoopRunInMode(.defaultMode, 0.04, true)
        }
        return reply.packets
    }

    private func sendReport(_ bytes: [UInt8]) throws {
        let type = link == .usb ? kIOHIDReportTypeFeature : kIOHIDReportTypeOutput
        guard IOHIDDeviceSetReport(device, type, Int(bytes[0]), bytes, bytes.count) == kIOReturnSuccess
        else { throw LightingError.transfer }
    }

    func stream(_ packets: [[UInt8]]) throws {
        if link == .receiver { Receiver.transaction.lock() }
        defer { if link == .receiver { Receiver.transaction.unlock() } }
        for (index, packet) in packets.enumerated() {
            if index > 0 { usleep(11_000) }
            try sendReport(packet)
        }
    }

    private func request(command: UInt8, length: Int) throws -> [UInt8] {
        guard link == .usb else { throw LightingError.cable }
        let request = LightingReports.feature(command, readLength: length)
        try sendReport(request)
        usleep(20_000)
        var response = [UInt8](repeating: 0, count: 520)
        response[0] = 6
        var size = response.count
        let result = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 6, &response, &size)
        guard result == kIOReturnSuccess, size >= length + 8,
              response.prefix(3) == request.prefix(3), response[5] == 0 else { throw LightingError.transfer }
        return Array(response[8..<(8 + length)])
    }

    func readPage() throws -> [UInt8] {
        if link == .receiver { return try LightingReports.radioPage(receiverRead(0x44)) }
        for attempt in 0..<3 {
            if attempt > 0 { usleep(70_000) }
            if let page = try? request(command: 0x84, length: 128),
               (try? BoardSettings(page: page, model: model)) != nil { return page }
        }
        throw LightingError.page
    }

    func apply(_ settings: BoardSettings) throws -> BoardSettings {
        guard link == .usb else { throw LightingError.cable }
        let original = try readPage()
        let proposed = try settings.patched(page: original, model: model)
        if original == proposed { return settings }

        let folder = BoardSettings.backupDirectory
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = "F75-\(String(model, radix: 16))-\(Int(Date().timeIntervalSince1970))-\(UUID()).bin"
        try Data(original).write(to: folder.appending(path: name), options: .atomic)
        try Task.checkCancellation()
        try sendReport(LightingReports.feature(0x04, payload: proposed))
        usleep(100_000)
        guard let stored = try? readPage(), stored == proposed else { throw LightingError.verify }
        return try BoardSettings(page: stored, model: model)
    }
}

actor LightingHardware {
    static let shared = LightingHardware()
    private var connection: LightingConnection?
    private var lastPackets: [[UInt8]] = []
    private var lastSent = 0.0

    func stop() {
        connection = nil
        lastPackets = []
        lastSent = 0
    }

    func send(_ colors: [[UInt8]]) throws -> LightingLink {
        try Task.checkCancellation()
        let session = try connection ?? LightingConnection()
        connection = session
        let usb = session.link == .usb
        let packets = try usb ? [LightingReports.usb(colors)] : LightingReports.radio(colors)
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now - lastSent
        if packets == lastPackets && elapsed < 0.4 { return session.link }
        let delay = (usb ? 0.05 : 0.1) - elapsed
        if delay > 0 { usleep(UInt32(delay * 1_000_000)) }
        try Task.checkCancellation()
        do {
            lastSent = ProcessInfo.processInfo.systemUptime
            try session.stream(packets)
            lastPackets = packets
            return session.link
        } catch {
            stop()
            throw error
        }
    }

    func readSettings() throws -> (BoardSettings, LightingLink) {
        let session = try LightingConnection()
        return (try BoardSettings(page: session.readPage(), model: session.model), session.link)
    }

    func apply(_ settings: BoardSettings) throws -> BoardSettings {
        stop()
        return try LightingConnection(cableOnly: true).apply(settings)
    }
}

import Foundation
import IOKit.hid

enum Receiver {
    // Do not interleave a battery query with a batch of lighting packets.
    static let transaction = NSLock()
    static let query: [UInt8] = [0x13, 0x4a] + Array(repeating: 0, count: 17) + [0x5d]

    static func parse(_ packet: [UInt8]) -> Reading? {
        guard packet.count == 20, packet[0] == 0x13, packet[1] == 0x4a,
              packet[2] & 0x80 == 0, packet.dropLast().reduce(0, &+) == packet.last,
              (1...100).contains(packet[5]) else { return nil }
        // When cabled some firmware reports 100 regardless of the actual level.
        return packet[6] == 0x10 ? .pluggedIn : .level(Int(packet[5]), .receiver)
    }

    private final class Reply {
        var reading: Reading?
    }

    // A short-lived, shared connection to the vendor collection only. All callbacks
    // run on this worker's run loop, which is unscheduled before freeing the buffer.
    static func read() -> Reading {
        transaction.lock()
        defer { transaction.unlock() }
        let manager = IOHIDManagerCreate(nil, 0)
        let match: [String: Any] = [
            "Transport": "USB", "VendorID": 0x3554, "ProductID": 0xfa09,
            "PrimaryUsagePage": 0xff02, "PrimaryUsage": 2
        ]
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)
        guard let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>,
              let device = devices.first else { return .offline }
        guard devices.count == 1 else { return .multiple }
        let result = IOHIDDeviceOpen(device, 0)
        guard result == kIOReturnSuccess else {
            return IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted ? .busy : .permission
        }
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
        let reply = Reply()
        let loop = CFRunLoopGetCurrent()!
        let mode = CFRunLoopMode.defaultMode.rawValue
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, { context, result, _, _, id, bytes, count in
            guard result == kIOReturnSuccess, id == 0x13, count == 20, let context,
                  let reading = Receiver.parse(Array(UnsafeBufferPointer(start: bytes, count: count))) else { return }
            Unmanaged<Reply>.fromOpaque(context).takeUnretainedValue().reading = reading
        }, Unmanaged.passUnretained(reply).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, loop, mode)
        defer {
            IOHIDDeviceUnscheduleFromRunLoop(device, loop, mode)
            IOHIDDeviceClose(device, 0)
            buffer.deallocate()
            withExtendedLifetime(reply) {}
        }
        guard IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0x13, query, query.count) == kIOReturnSuccess
        else { return .busy }

        let deadline = ProcessInfo.processInfo.systemUptime + 1.5
        while reply.reading == nil && ProcessInfo.processInfo.systemUptime < deadline {
            CFRunLoopRunInMode(.defaultMode, 0.05, true)
        }
        return reply.reading ?? .noReply
    }
}

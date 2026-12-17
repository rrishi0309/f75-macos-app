import AppKit
import IOKit
import ServiceManagement

@MainActor
final class Monitor: ObservableObject {
    let battery = BatteryStore()
    @Published private(set) var reading: Reading = .checking
    @Published private(set) var refreshing = false
    @Published private(set) var checked: Date?
    @Published var loginStatus = SMAppService.mainApp.status
    @Published var loginError: String?
    @Published var showPercent = UserDefaults.standard.object(forKey: "showPercent") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(showPercent, forKey: "showPercent")
            onChange?()
        }
    }
    var onReading: ((Reading, Reading) -> Void)?
    var onChange: (() -> Void)?
    private var timer: Timer?
    private var wakeCheck: Timer?
    private var sawIdle = false
    private var watcher: DeviceWatcher?
    private var refreshAgain = false
    private var deferred: DispatchWorkItem?

    func start() {
        watcher = DeviceWatcher { [weak self] in self?.deviceChanged() }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(deviceChanged),
            name: NSWorkspace.didWakeNotification, object: nil)
        timer = Timer.scheduledTimer(withTimeInterval: 120, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                // Leave a sleeping keyboard alone while the Mac is idle.
                if CGEventSource.secondsSinceLastEventType(.combinedSessionState,
                    eventType: CGEventType(rawValue: ~UInt32(0))!) < 120 {
                    self?.refresh()
                }
            }
        }
        timer?.tolerance = 10
        refresh()
    }

    @objc private func deviceChanged() {
        deferred?.cancel()
        let task = DispatchWorkItem { [weak self] in self?.refresh() }
        deferred = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: task)
    }

    func refresh() {
        if refreshing {
            refreshAgain = true
            return
        }
        refreshing = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let result = Reading.current()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.refreshing = false
                let previous = self.reading
                let now = Date()
                self.reading = result
                self.checked = now
                self.battery.receive(result, at: now)
                self.watchForActivity(after: result)
                self.onReading?(previous, result)
                self.onChange?()
                if self.refreshAgain {
                    self.refreshAgain = false
                    self.refresh()
                }
            }
        }
    }

    // A sleeping receiver stays enumerated. Recheck after the user comes back,
    // without collecting key events or continuously polling the receiver.
    private func watchForActivity(after reading: Reading) {
        wakeCheck?.invalidate()
        wakeCheck = nil
        guard reading == .noReply else { return }
        sawIdle = false
        wakeCheck = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { timer.invalidate(); return }
                let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState,
                    eventType: CGEventType(rawValue: UInt32.max)!)
                if idle > 5 { self.sawIdle = true }
                else if self.sawIdle {
                    timer.invalidate()
                    self.refresh()
                }
            }
        }
    }

    func toggleLogin(_ enable: Bool) {
        loginError = nil
        do {
            if enable { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            loginError = error.localizedDescription
        }
        loginStatus = SMAppService.mainApp.status
    }
}

// Watch arrival and removal in the registry, without opening the keyboard for input.
private final class DeviceWatcher {
    private let port: IONotificationPortRef
    private var iterators: [io_iterator_t] = []
    private let changed: () -> Void

    init?(changed: @escaping () -> Void) {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return nil }
        self.port = port
        self.changed = changed
        IONotificationPortSetDispatchQueue(port, .main)
        for kind in [kIOFirstMatchNotification, kIOTerminatedNotification] {
            var iterator: io_iterator_t = 0
            let match: [String: Any] = ["IOProviderClass": "IOHIDDevice", "IOPropertyMatch": [["VendorID": 0x3554], ["VendorID": 0x258a, "ProductID": 0x010c]]]
            let result = IOServiceAddMatchingNotification(port, kind, match as CFDictionary, { context, iterator in
                DeviceWatcher.drain(iterator)
                guard let context else { return }
                Unmanaged<DeviceWatcher>.fromOpaque(context).takeUnretainedValue().changed()
            }, Unmanaged.passUnretained(self).toOpaque(), &iterator)
            if result == KERN_SUCCESS {
                iterators.append(iterator)
                Self.drain(iterator)
            }
        }
    }

    private static func drain(_ iterator: io_iterator_t) {
        while case let item = IOIteratorNext(iterator), item != 0 { IOObjectRelease(item) }
    }

    deinit {
        for iterator in iterators { IOObjectRelease(iterator) }
        IONotificationPortDestroy(port)
    }
}

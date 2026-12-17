import Foundation
import UserNotifications

struct BatterySample: Codable, Equatable, Identifiable {
    let time: Date
    let level: Int
    let link: Connection
    var id: Date { time }

    init?(_ reading: Reading, at time: Date) {
        guard case let .level(level, link) = reading, (0...100).contains(level), link != .usb else { return nil }
        self.time = time
        self.level = level
        self.link = link
    }
}

struct BatteryLog {
    private(set) var samples: [BatterySample]
    static let week: TimeInterval = 7 * 86400

    init(samples: [BatterySample] = [], now: Date = Date()) {
        self.samples = samples
        prune(at: now)
    }

    mutating func prune(at now: Date) {
        samples.removeAll { now.timeIntervalSince($0.time) > Self.week || $0.time > now }
    }

    mutating func record(_ sample: BatterySample) {
        prune(at: sample.time)
        if let last = samples.last {
            let elapsed = sample.time.timeIntervalSince(last.time)
            if elapsed < 60 { samples.removeLast() }
            else if elapsed < 600 && last.link == sample.link && last.level == sample.level { return }
        }
        samples.append(sample)
    }

    // Never draw a continuous discharge line across a night offline or a transport switch.
    func segments(since start: Date) -> [[BatterySample]] {
        var result = [[BatterySample]]()
        for sample in samples where sample.time >= start {
            if let last = result.last?.last, last.link == sample.link, sample.time.timeIntervalSince(last.time) < 1200 {
                result[result.count - 1].append(sample)
            } else {
                result.append([sample])
            }
        }
        return result
    }
}

struct LowBatteryRule {
    var alerted = false

    mutating func shouldNotify(level: Int, threshold: Int) -> Bool {
        guard threshold > 0 else { alerted = false; return false }
        if level >= threshold + 5 { alerted = false }
        guard !alerted, level <= threshold else { return false }
        alerted = true
        return true
    }
}

@MainActor
final class BatteryStore: ObservableObject {
    @Published private(set) var last: BatterySample?
    @Published private(set) var log: BatteryLog
    @Published private(set) var tracking: Bool
    @Published private(set) var threshold: Int
    @Published private(set) var permissionError: String?
    @Published private(set) var requesting = false
    private var rule: LowBatteryRule
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let enabled = defaults.bool(forKey: "battery.tracking")
        tracking = enabled
        let data = defaults.data(forKey: "battery.samples") ?? Data()
        let saved = (try? JSONDecoder().decode([BatterySample].self, from: data)) ?? []
        let history = BatteryLog(samples: enabled ? saved : [])
        log = history
        last = history.samples.last
        threshold = defaults.integer(forKey: "battery.threshold")
        rule = LowBatteryRule(alerted: defaults.bool(forKey: "battery.alerted"))
        persist()
    }

    func receive(_ reading: Reading, at now: Date = Date()) {
        guard let sample = BatterySample(reading, at: now) else {
            if let oldest = log.samples.first, now.timeIntervalSince(oldest.time) > BatteryLog.week {
                log.prune(at: now)
                persist()
            }
            return
        }
        last = sample
        if tracking {
            let prior = log.samples.last
            let oldest = log.samples.first
            log.record(sample)
            if prior != log.samples.last || oldest != log.samples.first { persist() }
        }
        guard threshold > 0 else { return }
        let notify = rule.shouldNotify(level: sample.level, threshold: threshold)
        defaults.set(rule.alerted, forKey: "battery.alerted")
        if notify { sendAlert(sample.level) }
    }

    func setTracking(_ enabled: Bool, current: Reading, checked: Date?) {
        tracking = enabled
        defaults.set(enabled, forKey: "battery.tracking")
        log = BatteryLog()
        if enabled, let checked, let sample = BatterySample(current, at: checked) {
            log.record(sample)
        }
        persist()
    }

    private func persist() {
        if tracking, let data = try? JSONEncoder().encode(log.samples) {
            defaults.set(data, forKey: "battery.samples")
        } else {
            defaults.removeObject(forKey: "battery.samples")
        }
    }

    func setAlert(_ level: Int, current: Reading) {
        guard !requesting else { return }
        permissionError = nil
        guard Bundle.main.bundleIdentifier != nil else {
            permissionError = "Open F75.app to enable battery notifications."
            return
        }
        if level == 0 {
            configure(0)
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["F75.low"])
            return
        }
        requesting = true
        Task {
            defer { requesting = false }
            let allowed = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            guard allowed == true else {
                configure(0)
                permissionError = "Allow F75 in System Settings → Notifications, then choose a level again."
                return
            }
            configure(level)
            if let value = current.percent, rule.shouldNotify(level: value, threshold: level) {
                defaults.set(true, forKey: "battery.alerted")
                sendAlert(value)
            }
        }
    }

    private func configure(_ level: Int) {
        threshold = level
        defaults.set(level, forKey: "battery.threshold")
        rule.alerted = false
        defaults.set(false, forKey: "battery.alerted")
    }

    private func sendAlert(_ level: Int) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = "AULA F75 battery is low"
        content.body = "\(level)% remaining. Connect your keyboard to USB-C to charge."
        content.sound = .default
        let request = UNNotificationRequest(identifier: "F75.low", content: content, trigger: nil)
        Task {
            do { try await UNUserNotificationCenter.current().add(request) }
            catch {
                configure(0)
                permissionError = "Couldn’t send a battery alert. Check Notifications in System Settings."
            }
        }
    }
}

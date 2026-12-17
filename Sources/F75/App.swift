import SwiftUI
import UserNotifications

@main
@MainActor
enum F75App {
    static func main() {
        if CommandLine.arguments.contains("--status") {
            let reading = Reading.current()
            print("AULA F75 · \(reading.connection?.rawValue ?? reading.detail) · \(reading.title)")
            return
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private let studio = Studio()
    private let monitor = Monitor()
    private let popover = NSPopover()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

    func applicationDidFinishLaunching(_ notification: Notification) {
        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().delegate = self
        }
        let host = NSHostingController(rootView: Panel(monitor: monitor, lighting: studio.lighting) { [weak self] section in
            guard let self else { return }
            self.popover.performClose(nil)
            self.studio.section = section
            self.studio.show(self.monitor)
        })
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.behavior = .transient
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        monitor.onReading = { [weak self] previous, current in
            self?.studio.readingChanged(from: previous, to: current)
        }
        monitor.onChange = { [weak self] in self?.update() }
        update()
        monitor.start()
        studio.run()
        if CommandLine.arguments.contains("--controls") { studio.show(monitor) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        studio.show(monitor)
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        studio.lighting.stop()
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    private func update() {
        guard let button = item.button else { return }
        let reading = monitor.reading
        let symbol: String
        switch reading {
        case .wired, .pluggedIn: symbol = "powerplug.fill"
        case .permission, .busy, .multiple: symbol = "exclamationmark.triangle"
        case .level(let value, _) where value <= 20: symbol = "battery.25"
        default: symbol = "keyboard"
        }
        let title = monitor.showPercent && reading.percent != nil ? " \(reading.title)" : ""
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "F75")
        button.title = title
        button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
        let summary = ["AULA F75", reading.connection?.rawValue, reading.title].compactMap { $0 }.joined(separator: " · ")
        button.toolTip = summary
        button.setAccessibilityLabel(summary)
    }

    @objc private func toggle() {
        guard let button = item.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            monitor.refresh()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}

import SwiftUI
import ServiceManagement
import Combine

enum SectionID: String, CaseIterable {
    case lighting = "Live lighting", battery = "Battery", macros = "Text macros", idle = "Sleep & power", onboard = "Onboard effects"
    var symbol: String {
        switch self {
        case .lighting: return "lightbulb"
        case .battery: return "battery.75"
        case .macros: return "command"
        case .idle: return "moon.zzz"
        case .onboard: return "keyboard"
        }
    }
}

@MainActor
final class Studio: ObservableObject {
    let lighting = LightingModel()
    let macros = MacroStore()
    let board = BoardEditor()
    @Published var section = SectionID.lighting
    @Published var timeout = UserDefaults.standard.object(forKey: "idleSeconds") as? Int ?? 60 {
        didSet { UserDefaults.standard.set(timeout, forKey: "idleSeconds"); checkIdle() }
    }
    @Published var blackout = UserDefaults.standard.object(forKey: "keepDark") as? Bool ?? true {
        didSet { UserDefaults.standard.set(blackout, forKey: "keepDark"); checkIdle() }
    }
    @Published var resume = UserDefaults.standard.bool(forKey: "resumeLighting") {
        didSet {
            UserDefaults.standard.set(resume, forKey: "resumeLighting")
            if !resume { resumePending = false }
        }
    }
    private var resumePending = false
    private var lightingSubscription: AnyCancellable?
    private var timer: Timer?
    private var screenAsleep = false
    private var window: NSWindow?

    func run() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification] {
            center.addObserver(self, selector: #selector(sleep), name: name, object: nil)
        }
        center.addObserver(self, selector: #selector(wake), name: NSWorkspace.screensDidWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
        resumePending = resume
        lightingSubscription = lighting.$isRunning.removeDuplicates().sink { [weak self] running in
            self?.timer?.invalidate()
            self?.timer = nil
            guard running else { return }
            self?.timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkIdle() }
            }
        }
    }

    @objc private func sleep() {
        screenAsleep = true
        checkIdle()
    }
    @objc private func wake() {
        screenAsleep = false
        checkIdle()
    }

    static func shouldDim(timeout: Int, elapsed: Double, asleep: Bool) -> Bool {
        asleep || (timeout > 0 && elapsed >= Double(timeout))
    }

    private func checkIdle() {
        guard lighting.isRunning else { return }
        let elapsed = CGEventSource.secondsSinceLastEventType(.combinedSessionState,
            eventType: CGEventType(rawValue: UInt32.max)!)
        let dim = Self.shouldDim(timeout: timeout, elapsed: elapsed, asleep: screenAsleep)
        lighting.setIdle(dim, keepDark: blackout && !screenAsleep)
    }

    func readingChanged(from previous: Reading, to current: Reading) {
        if previous.connection != current.connection {
            board.invalidate()
            if lighting.isRunning { lighting.stop() }
        }
        if resumePending && current.canControlLighting {
            resumePending = false
            lighting.start()
        }
    }

    func show(_ monitor: Monitor) {
        if window == nil {
            let view = StudioView(studio: self, monitor: monitor, lighting: lighting)
            let controller = NSHostingController(rootView: view)
            let panel = NSWindow(contentViewController: controller)
            panel.styleMask = [.titled, .closable, .miniaturizable]
            panel.title = "AULA F75"
            panel.isReleasedWhenClosed = false
            panel.setFrameAutosaveName("F75Controls")
            window = panel
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct StudioView: View {
    @ObservedObject var studio: Studio
    @ObservedObject var monitor: Monitor
    @ObservedObject var lighting: LightingModel
    @Environment(\.colorScheme) private var scheme
    private var teal: Color { scheme == .dark ? .mint : Color(red: 0.01, green: 0.45, blue: 0.39) }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("AULA F75").font(.system(size: 17, weight: .bold, design: .rounded))
                        Text(monitor.reading.connection?.rawValue ?? "No connection")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(.bottom, 22)
                ForEach(SectionID.allCases, id: \.self) { tab in
                    if tab == .onboard {
                        Text("KEYBOARD").foregroundStyle(.secondary).font(.caption.weight(.semibold))
                            .padding(.leading, 10).padding(.top, 17)
                    }
                    Button {
                        studio.section = tab
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: tab.symbol).frame(width: 20)
                            Text(tab.rawValue).fontWeight(studio.section == tab ? .semibold : .regular)
                        }
                        .foregroundStyle(studio.section == tab ? teal : Color.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10).background(studio.section == tab ? teal.opacity(0.13) : .clear,
                                                in: RoundedRectangle(cornerRadius: 9))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    .accessibilityAddTraits(studio.section == tab ? .isSelected : [])
                }
                Spacer()
                if lighting.isRunning {
                    HStack {
                        Image(systemName: lighting.scene.effect.icon).foregroundStyle(teal)
                        Text(lighting.isIdle ? "Idle" : lighting.scene.effect.rawValue)
                        Spacer()
                        Button { lighting.stop() } label: { Image(systemName: "stop.fill") }
                            .accessibilityLabel("Stop lighting").help("Stop lighting")
                    }.padding(.horizontal, 9)
                }
                Divider().padding(.vertical, 8)
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text(monitor.reading.percent != nil ? "Battery" : monitor.reading.title)
                            .font(.callout.weight(.medium)).lineLimit(2)
                        Spacer()
                        if let value = monitor.reading.percent {
                            Text("\(value)%").monospacedDigit().fontWeight(.semibold)
                        }
                        Button { monitor.refresh() } label: { Image(systemName: "arrow.clockwise") }
                            .buttonStyle(.plain).help("Refresh battery").disabled(monitor.refreshing)
                    }
                    if let value = monitor.reading.percent {
                        ProgressView(value: Double(value), total: 100).tint(value <= 20 ? .orange : teal)
                    }
                    if let checked = monitor.checked {
                        Text("Checked \(checked, style: .time)").font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(.horizontal, 8)
            }
            .padding(.horizontal, 12).padding(.vertical, 22).frame(width: 198)
            .background(teal.opacity(0.045))
            Divider()
            Group {
                switch studio.section {
                case .lighting: LightingView(model: lighting, reading: monitor.reading)
                case .battery: BatteryView(monitor: monitor, battery: monitor.battery)
                case .macros: MacroView(store: studio.macros)
                case .idle: SleepView(studio: studio, monitor: monitor, board: studio.board, lighting: lighting)
                case .onboard: BoardView(board: studio.board, lighting: lighting, reading: monitor.reading, sleepOnly: false)
                }
            }.frame(width: 730, height: 600)
        }
        .tint(teal)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

func durationLabel(_ seconds: Int) -> String {
    if seconds == 0 { return "Never" }
    if seconds % 60 != 0 { return "\(seconds) seconds" }
    return seconds == 60 ? "1 minute" : "\(seconds / 60) minutes"
}

struct SleepView: View {
    @ObservedObject var studio: Studio
    @ObservedObject var monitor: Monitor
    @ObservedObject var board: BoardEditor
    @ObservedObject var lighting: LightingModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Sleep & power").font(.system(size: 23, weight: .bold, design: .rounded))
                VStack(alignment: .leading, spacing: 14) {
                    Label("On this Mac", systemImage: "desktopcomputer").font(.headline)
                    HStack {
                        Text("When your Mac is idle for")
                        Spacer()
                        Picker("Idle time", selection: $studio.timeout) {
                            ForEach([0, 15, 30, 60, 90, 120, 180, 300, 600, 900, 1200, 1800, 3600], id: \.self) {
                                Text(durationLabel($0)).tag($0)
                            }
                        }.labelsHidden().frame(width: 160)
                    }
                    HStack {
                        Text("Live RGB")
                        Spacer()
                        Picker("Idle behavior", selection: $studio.blackout) {
                            Text("Turn off RGB").tag(true)
                            Text("Pause effects").tag(false)
                        }.pickerStyle(.segmented).labelsHidden().frame(width: 270).disabled(studio.timeout == 0)
                    }
                    Text(studio.blackout
                        ? "While live lighting runs, F75 sends black frames until you return. This keeps LEDs dark but can keep the keyboard awake."
                        : "Stop streaming until you return. The keyboard can show its stored effect before its own sleep timer runs out.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Divider()
                    Toggle("Resume the last live scene when F75 opens", isOn: $studio.resume)
                    Toggle("Open F75 at login", isOn: Binding(get: {
                        monitor.loginStatus == .enabled || monitor.loginStatus == .requiresApproval
                    }, set: monitor.toggleLogin))
                    if monitor.loginStatus == .requiresApproval {
                        Button("Approve in Login Items") { SMAppService.openSystemSettingsLoginItems() }
                    }
                    if let message = monitor.loginError { Text(message).foregroundStyle(.secondary) }
                }
                .toggleStyle(.switch).padding(18)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
                BoardView(board: board, lighting: lighting, reading: monitor.reading, sleepOnly: true)
            }.padding(24)
        }
        .onAppear { monitor.loginStatus = SMAppService.mainApp.status }
    }
}

import ServiceManagement
import SwiftUI

struct Panel: View {
    @ObservedObject var monitor: Monitor
    @ObservedObject var lighting: LightingModel
    var openControls: (SectionID) -> Void
    @State private var preferences = false
    @Environment(\.colorScheme) private var scheme

    private var reading: Reading { monitor.reading }
    private var mint: Color {
        scheme == .dark ? Color(red: 0.30, green: 0.89, blue: 0.76) : Color(red: 0.01, green: 0.52, blue: 0.44)
    }
    private var color: Color { (reading.percent ?? 100) <= 20 ? .orange : mint }

    var body: some View {
        VStack(spacing: 0) {
            if preferences {
                settings
            } else {
                HStack(spacing: 8) {
                    Text("AULA F75").font(.system(size: 19, weight: .bold, design: .rounded))
                    Spacer()
                    if let connection = reading.connection {
                        Circle().fill(mint).frame(width: 7, height: 7)
                        Text(connection.rawValue).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 20)
                if lighting.isRunning {
                    LightingPreview(model: lighting, meter: lighting.meter, reduceMotion: true)
                        .frame(width: 318, height: 130).padding(.vertical, 12)
                } else {
                    KeyboardArt().frame(width: 318, height: 122).padding(.vertical, 16)
                }
                battery.padding(.horizontal, 22).padding(.bottom, 16)
                if reading.canControlLighting || lighting.isRunning {
                    quickLighting.padding(.horizontal, 22).padding(.bottom, 16)
                }
                HStack {
                    Button { openControls(.lighting) } label: {
                        Label("Keyboard controls", systemImage: "slider.horizontal.3")
                            .frame(maxWidth: .infinity)
                    }.controlSize(.large).buttonStyle(.borderedProminent).tint(mint)
                    Button { openControls(.battery) } label: {
                        Image(systemName: "chart.xyaxis.line").frame(width: 20)
                    }.controlSize(.large).accessibilityLabel("Battery and alerts").help("Battery and alerts")
                }.padding(.horizontal, 22).padding(.bottom, 16)
                Divider()
                HStack(spacing: 6) {
                    if monitor.refreshing {
                        ProgressView().controlSize(.small).frame(width: 26, height: 26)
                    } else {
                        icon("arrow.clockwise", "Refresh battery") { monitor.refresh() }
                    }
                    if let checked = monitor.checked {
                        Text("Checked \(checked.formatted(date: .omitted, time: .shortened))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    icon("gearshape", "Settings") {
                        monitor.loginStatus = SMAppService.mainApp.status
                        preferences = true
                    }
                    icon("power", "Quit F75") { NSApp.terminate(nil) }
                }
                .padding(.horizontal, 16).padding(.vertical, 9)
            }
        }
        .frame(width: 350)
        .background(LinearGradient(colors: [mint.opacity(0.085), .clear],
                                   startPoint: .topLeading, endPoint: .center))
        .background(scheme == .dark ? Color(red: 0.115, green: 0.14, blue: 0.17)
                                     : Color(red: 0.97, green: 0.98, blue: 0.99))
        .onDisappear { preferences = false }
    }

    @ViewBuilder private var battery: some View {
        if let level = reading.percent {
            HStack(spacing: 20) {
                Text("\(level)%")
                    .font(.system(size: 38, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                VStack(alignment: .leading, spacing: 7) {
                    Text(level <= 20 ? "Low battery" : "Battery level")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    GeometryReader { proxy in
                        let width = proxy.size.width
                        let segments = HStack(spacing: 3) {
                            ForEach(0..<20, id: \.self) { _ in
                                RoundedRectangle(cornerRadius: 2)
                            }
                        }
                        segments.foregroundStyle(Color.secondary.opacity(0.2))
                            .overlay(alignment: .leading) {
                                segments.foregroundStyle(color)
                                    .mask(alignment: .leading) {
                                        Rectangle().frame(width: width * CGFloat(level) / 100)
                                    }
                            }
                    }.frame(height: 12)
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Label(reading.title, systemImage: reading == .pluggedIn ? "powerplug" : "keyboard")
                    .font(.headline)
                Text(reading.detail).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let last = monitor.battery.last { LastReading(sample: last) }
                ConnectionActions(reading: reading)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var quickLighting: some View {
        VStack(spacing: 10) {
            Divider()
            HStack(spacing: 8) {
                Text(lighting.isIdle ? "Idle" : "Live lighting").font(.body.weight(.medium))
                Spacer()
                PresetMenu(model: lighting, compact: true)
                Toggle("Live lighting", isOn: Binding(get: { lighting.isRunning }, set: { enable in
                    if enable { lighting.start() } else { lighting.stop() }
                })).labelsHidden().toggleStyle(.switch).tint(mint)
            }
            if lighting.isRunning {
                HStack {
                    Image(systemName: "sun.max")
                    Slider(value: $lighting.scene.brightness, in: 0...1)
                        .tint(mint).accessibilityLabel("Brightness")
                    Text(lighting.scene.brightness, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit().frame(width: 40)
                    Button("Pause 3s") { lighting.pauseForFn() }.controlSize(.small)
                        .disabled(lighting.isIdle || lighting.isPaused).help("Pause for Fn shortcuts")
                }
            } else if let error = lighting.error {
                Text(error).foregroundStyle(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack {
                icon("chevron.left", "Back") { preferences = false }
                Text("Settings").font(.headline)
            }
            Toggle("Show percentage in menu bar", isOn: $monitor.showPercent)
            Toggle("Open at login", isOn: Binding(get: {
                monitor.loginStatus == .enabled || monitor.loginStatus == .requiresApproval
            }, set: monitor.toggleLogin))
            if monitor.loginStatus == .requiresApproval {
                Button("Approve in Login Items") { SMAppService.openSystemSettingsLoginItems() }
            }
            if let error = monitor.loginError {
                Text(error).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            Text("F75 checks every two minutes while you use your Mac. Open the menu to check immediately.")
            Text("On the keyboard, press Fn + B to see the charge on the number row.")
                .foregroundStyle(.secondary)
        }
        .toggleStyle(.switch)
        .tint(mint)
        .fixedSize(horizontal: false, vertical: true)
        .padding(22)
    }

    private func icon(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium))
                .frame(width: 26, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .accessibilityLabel(label)
        .help(label)
    }
}

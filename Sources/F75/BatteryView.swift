import SwiftUI
import Charts

struct BatteryView: View {
    @ObservedObject var monitor: Monitor
    @ObservedObject var battery: BatteryStore
    @State private var week = false
    @State private var confirmClear = false
    @Environment(\.colorScheme) private var scheme
    private var accent: Color { scheme == .dark ? .mint : Color(red: 0.01, green: 0.45, blue: 0.39) }
    private var reading: Reading { monitor.reading }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Battery").font(.system(size: 23, weight: .bold, design: .rounded))
                    Spacer()
                    if monitor.refreshing { ProgressView().controlSize(.small) }
                    Button { monitor.refresh() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                        .disabled(monitor.refreshing)
                }
                HStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 5) {
                        if let level = reading.percent {
                            Text("\(level)%").font(.system(size: 42, weight: .semibold, design: .rounded))
                            Text(reading.connection?.rawValue ?? "").font(.headline)
                            if let checked = monitor.checked {
                                Text("Checked \(checked, style: .time)").foregroundStyle(.secondary)
                            }
                        } else {
                            Text(reading.title).font(.headline)
                            Text(reading.detail).font(.callout).foregroundStyle(.secondary)
                            if let last = battery.last { LastReading(sample: last) }
                            ConnectionActions(reading: reading)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    KeyboardArt().frame(width: 280, height: 110)
                }
                .padding(16)
                .background(LinearGradient(colors: [accent.opacity(0.13), accent.opacity(0.04)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 16))

                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Label("Low battery alert", systemImage: "bell").font(.headline)
                        Spacer()
                        if battery.requesting { ProgressView().controlSize(.small) }
                        Picker("Alert at", selection: Binding(get: { battery.threshold },
                            set: { battery.setAlert($0, current: reading) })) {
                            Text("Off").tag(0)
                            ForEach([10, 15, 20, 25, 30], id: \.self) { Text("\($0)%").tag($0) }
                        }.frame(width: 155).disabled(battery.requesting)
                    }
                    if let error = battery.permissionError {
                        Text(error).foregroundStyle(.secondary)
                        Button("Notification settings") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    } else {
                        Text("Get one notification when your F75 reaches the selected level.").foregroundStyle(.secondary)
                    }
                }.padding(.horizontal, 4)
                Divider()
                HStack {
                    Label("Battery history", systemImage: "chart.xyaxis.line").font(.headline)
                    Spacer()
                    if battery.tracking {
                        Picker("Period", selection: $week) {
                            Text("24 hours").tag(false)
                            Text("7 days").tag(true)
                        }.labelsHidden().pickerStyle(.segmented).frame(width: 156)
                    }
                    Toggle("Save history", isOn: Binding(get: { battery.tracking }, set: { enabled in
                        if enabled { battery.setTracking(true, current: reading, checked: monitor.checked) }
                        else { confirmClear = true }
                    })).toggleStyle(.switch).labelsHidden().accessibilityLabel("Save battery history")
                }
                if battery.tracking {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        chart(until: max(context.date, monitor.checked ?? context.date))
                    }
                    Text("Saved on this Mac for seven days. Gaps indicate missing readings or connection changes.")
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "chart.line.uptrend.xyaxis").font(.system(size: 30)).foregroundStyle(accent)
                        Text("See how long a charge lasts").font(.headline)
                        Text("Turn on history to keep seven days of readings on this Mac.")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity).frame(height: 150)
                    .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding(24)
        }
        .alert("Turn off history and delete saved readings?", isPresented: $confirmClear) {
            Button("Cancel", role: .cancel) {}
            Button("Turn off and delete", role: .destructive) {
                battery.setTracking(false, current: reading, checked: nil)
            }
        }
    }

    @ViewBuilder private func chart(until end: Date) -> some View {
        let start = end.addingTimeInterval(week ? -BatteryLog.week : -86400)
        let groups = battery.log.segments(since: start)
        if groups.isEmpty {
            Text("Waiting for a wireless battery reading…")
                .frame(maxWidth: .infinity).frame(height: 150).foregroundStyle(.secondary)
        } else {
            Chart {
                ForEach(groups.indices, id: \.self) { index in
                    let group = groups[index]
                    ForEach(group) { sample in
                        LineMark(x: .value("Time", sample.time), y: .value("Charge", sample.level),
                                 series: .value("Session", index))
                            .interpolationMethod(.stepEnd)
                            .foregroundStyle(accent)
                    }
                    if let last = group.last {
                        PointMark(x: .value("Time", last.time), y: .value("Charge", last.level))
                            .foregroundStyle(accent)
                    }
                }
            }
            .chartXScale(domain: start...end)
            .chartYScale(domain: 0...100, range: .plotDimension(startPadding: 6, endPadding: 6))
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 25, 50, 75, 100]) { mark in
                    AxisGridLine()
                    AxisValueLabel { if let number = mark.as(Int.self) { Text("\(number)%") } }
                }
            }
            .chartXAxis {
                if week {
                    AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.abbreviated)) }
                } else {
                    AxisMarks(values: .stride(by: .hour, count: 4)) { _ in AxisValueLabel(format: .dateTime.hour()) }
                }
            }
            .frame(height: 155).padding(.horizontal, 5)
        }
    }
}

struct LastReading: View {
    let sample: BatterySample
    var body: some View {
        Text("Last reading · \(sample.level)% on \(sample.link.rawValue) · \(sample.time, style: .relative) ago")
            .font(.caption).foregroundStyle(.secondary)
    }
}

struct ConnectionActions: View {
    let reading: Reading
    @ViewBuilder var body: some View {
        if reading == .permission {
            HStack {
                Button("Input Monitoring") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
                        NSWorkspace.shared.open(url)
                    }
                }
                Button("Show app in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }
            }.controlSize(.small)
        } else if reading == .offline || reading == .bluetoothUnavailable {
            Button("Bluetooth Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }
}

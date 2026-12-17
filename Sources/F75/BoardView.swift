import SwiftUI

@MainActor
final class BoardEditor: ObservableObject {
    @Published private(set) var stored: BoardSettings?
    @Published private(set) var wired = false
    @Published var draft: BoardSettings?
    @Published var desiredSleep = UserDefaults.standard.object(forKey: "boardSleep") as? Int {
        didSet { UserDefaults.standard.set(desiredSleep, forKey: "boardSleep") }
    }
    @Published private(set) var working = false
    @Published private(set) var message = ""
    @Published private(set) var failed = false

    private var generation = 0
    func invalidate() {
        generation += 1
        stored = nil
        draft = nil
        wired = false
        failed = false
        message = ""
    }

    func read() {
        let revision = generation
        guard !working else { return }
        working = true
        message = "Reading the keyboard…"
        failed = false
        Task {
            defer { working = false }
            do {
                let (current, link) = try await LightingHardware.shared.readSettings()
                guard revision == generation else { return }
                wired = link == .usb
                stored = current
                draft = current
                if desiredSleep == nil { desiredSleep = current.sleepSeconds }
                message = wired ? "USB-C · \(current.modeDescription)" : "Read over 2.4 GHz. Connect USB-C in wired mode to save changes."
            } catch { if revision == generation { fail(error) } }
        }
    }

    func candidate(sleepOnly: Bool) -> BoardSettings? {
        guard wired, var result = stored else { return nil }
        if sleepOnly {
            guard let desiredSleep, BoardSettings.sleepOptions.contains(desiredSleep) else { return nil }
            result.sleepSeconds = desiredSleep
        } else if let draft {
            let sleep = result.sleepSeconds
            result = draft
            result.sleepSeconds = sleep
        }
        return result == stored ? nil : result
    }

    func write(_ candidate: BoardSettings) {
        let revision = generation
        guard !working else { return }
        working = true
        failed = false
        message = "Saving and verifying…"
        Task {
            defer { working = false }
            do {
                let result = try await LightingHardware.shared.apply(candidate)
                guard revision == generation else { return }
                stored = result
                draft = result
                message = "Saved on the keyboard and verified."
            } catch { if revision == generation { fail(error) } }
        }
    }

    private func fail(_ error: Error) {
        stored = nil
        draft = nil
        failed = true
        message = error.localizedDescription
    }
}

struct BoardView: View {
    @ObservedObject var board: BoardEditor
    @ObservedObject var lighting: LightingModel
    let reading: Reading
    let sleepOnly: Bool
    @State private var confirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !sleepOnly {
                Text("Onboard effects").font(.system(size: 23, weight: .bold, design: .rounded))
                Text("These settings live on the keyboard and stay active when F75 is closed.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 13) {
                Label(sleepOnly ? "Keyboard sleep" : "Built-in lighting", systemImage: "cable.connector").font(.headline)
                Text(sleepOnly
                     ? "Save a backlight timeout on the keyboard for use in any mode. Your preferred delay stays on this Mac until you apply it over USB-C."
                     : "Read the current mode over 2.4 GHz or USB-C. Use wired mode to save changes.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if sleepOnly {
                    HStack {
                        Text("Turn off after no keyboard activity")
                        Spacer()
                        Picker("Keyboard timeout", selection: Binding(
                            get: { board.desiredSleep ?? -1 }, set: { board.desiredSleep = $0 }
                        )) {
                            if board.desiredSleep == nil { Text("Read or choose…").tag(-1) }
                            ForEach(BoardSettings.sleepOptions, id: \.self) { value in
                                Text(durationLabel(value)).tag(value)
                            }
                        }.labelsHidden().frame(width: 160)
                    }
                    if let current = board.stored {
                        Text("On keyboard · \(durationLabel(current.sleepSeconds))").foregroundStyle(.secondary)
                    }
                } else if let value = board.draft {
                    if board.wired { editor(value) }
                    else {
                        LabeledContent("Active effect", value: value.modeDescription)
                        LabeledContent("Backlight timeout", value: durationLabel(value.sleepSeconds))
                        if value.canEditEffect && value.effect != 0 {
                            LabeledContent("Brightness", value: "\(value.brightness) / 9")
                        }
                    }
                }
                Divider()
                HStack {
                    Button("Read keyboard") { board.read() }.disabled(!reading.canControlLighting)
                    if board.working { ProgressView().controlSize(.small) }
                    Spacer()
                    Button(sleepOnly ? "Apply sleep timer…" : "Apply effect…") { confirming = true }
                        .buttonStyle(.borderedProminent)
                        .disabled(board.candidate(sleepOnly: sleepOnly) == nil)
                }
                if lighting.isRunning {
                    Text("Stop live lighting before reading or saving keyboard settings.").foregroundStyle(.orange)
                } else if let hint = reading.transportHint {
                    Text(hint).foregroundStyle(.secondary)
                    ConnectionActions(reading: reading)
                } else if !board.message.isEmpty {
                    Text(board.message).foregroundStyle(board.failed ? Color.orange : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .disabled(board.working || lighting.isRunning)
            .padding(18)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
            if !sleepOnly {
                HStack {
                    Text("Each write makes a local backup.").foregroundStyle(.secondary)
                    Spacer()
                    Button("Show backups") {
                        let directory = BoardSettings.backupDirectory
                        do {
                            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(directory)
                        } catch { NSApp.presentError(error) }
                    }
                }
                Spacer()
            }
        }
        .padding(sleepOnly ? 0 : 24)
        .task(id: lighting.isRunning ? nil : reading.connection) {
            refreshIfNeeded()
        }
        .alert("Save to the F75?", isPresented: $confirming) {
            Button("Cancel", role: .cancel) {}
            Button("Save to keyboard") {
                if !lighting.isRunning, let candidate = board.candidate(sleepOnly: sleepOnly) {
                    board.write(candidate)
                }
            }
        } message: {
            Text("This changes the keyboard’s built-in \(sleepOnly ? "sleep timer" : "lighting"). Keep the USB cable connected until verification finishes. Other unsaved onboard edits will reset.")
        }
    }

    private func refreshIfNeeded() {
        if board.stored == nil && !lighting.isRunning && reading.canControlLighting { board.read() }
    }

    private func field(_ key: WritableKeyPath<BoardSettings, Int>, _ fallback: Int) -> Binding<Int> {
        Binding(get: { board.draft?[keyPath: key] ?? fallback },
                set: { board.draft?[keyPath: key] = $0 })
    }

    @ViewBuilder private func editor(_ value: BoardSettings) -> some View {
        Picker("Effect", selection: Binding(get: { board.draft?.effect ?? value.effect },
                                           set: { board.draft?.selectEffect($0) })) {
            if !value.canEditEffect {
                Text("Current (\(value.effect))").tag(value.effect)
            }
            ForEach(BoardSettings.effectNames.keys.filter { $0 != 6 || value.supportsWheel }.sorted(), id: \.self) { id in
                Text("\(id) · \(BoardSettings.effectNames[id]!)").tag(id)
            }
        }
        if value.effect != 0, value.canEditEffect {
            Stepper("Brightness   \(value.brightness) / 9", value: field(\.brightness, 0), in: 0...9)
            if value.effect != 1 {
                Stepper("Speed   \(value.speed) / 4", value: field(\.speed, 0), in: 0...4)
            }
            if ![3, 15, 16, 17].contains(value.effect) {
                Picker("Color", selection: field(\.color, 0)) {
                    ForEach(BoardSettings.colorNames.keys.sorted(), id: \.self) { id in
                        Text(BoardSettings.colorNames[id]!).tag(id)
                    }
                }
            }
        }
    }
}

import SwiftUI

struct LightingView: View {
    @ObservedObject var model: LightingModel
    @State private var saving = false
    @State private var name = ""
    @State private var alternate = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    private var effect: LightEffect { model.scene.effect }
    private var tint: Color { scheme == .dark ? .mint : Color(red: 0.01, green: 0.48, blue: 0.40) }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Live lighting").font(.system(size: 23, weight: .bold, design: .rounded))
                Spacer()
                Menu("Presets") {
                    Button("Northern lights") { model.scene = LightScene() }
                    Button("Rainbow wheel · Effect 6") { model.scene = LightScene(effect: .wheel) }
                    Button("Sunset") { model.scene = LightScene(primary: 0xffb73e, secondary: 0xf63394) }
                    Button("Deep sea") { model.scene = LightScene(speed: 0.24, primary: 0x0c416a, secondary: 0x00efff) }
                    Button("Candlelight") { model.scene = LightScene(effect: .breathe, speed: 0.2, primary: 0xff9343) }
                    if !model.presets.isEmpty {
                        Divider()
                        ForEach(model.presets) { preset in
                            Button(preset.name) { model.scene = preset.scene }
                        }
                        Menu("Delete preset") {
                            ForEach(model.presets) { preset in
                                Button(preset.name, role: .destructive) { model.deletePreset(preset.id) }
                            }
                        }
                    }
                }.fixedSize()
                Button("Save preset…") { name = ""; saving = true }
                    .alert("Save a preset on this Mac", isPresented: $saving) {
                        TextField("Preset name", text: $name)
                        Button("Cancel", role: .cancel) {}
                        Button("Save") { model.addPreset(name) }
                            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
            }
            LightingPreview(model: model, meter: model.meter, reduceMotion: reduceMotion)
                .frame(maxWidth: .infinity).frame(height: 245)
                .background(RadialGradient(colors: [tint.opacity(0.19), Color.secondary.opacity(0.055)],
                                           center: .center, startRadius: 0, endRadius: 340),
                            in: RoundedRectangle(cornerRadius: 16))
            HStack(spacing: 6) {
                ForEach(LightEffect.allCases, id: \.self) { item in
                    Button {
                        model.scene.effect = item
                        alternate = false
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: item.icon).font(.system(size: 17))
                            Text(item.rawValue).font(.system(size: 12, weight: .medium))
                        }
                        .frame(maxWidth: .infinity).frame(height: 54)
                        .foregroundStyle(item == effect ? tint : .primary)
                        .background(item == effect ? tint.opacity(0.12) : Color.secondary.opacity(0.06),
                                    in: RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityAddTraits(item == effect ? .isSelected : [])
                }
            }
            VStack(spacing: 12) {
                controls
                    .frame(minHeight: 28)
                HStack(spacing: 28) {
                    slider("Brightness", $model.scene.brightness)
                    switch effect {
                    case .music: slider("Sensitivity", $model.scene.gain, range: 0.1...3)
                    case .wave, .breathe, .spectrum, .wheel: slider("Speed", $model.scene.speed)
                    case .paint: Text("Click or drag over keys to paint.").foregroundStyle(.secondary)
                    case .solid: EmptyView()
                    }
                }
            }.padding(.horizontal, 6)
            Spacer(minLength: 0)
            Divider()
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle().fill(model.isRunning ? tint : Color.secondary).frame(width: 7, height: 7)
                        Text(model.isPaused ? "Paused for Fn shortcuts" : model.status).font(.headline)
                    }
                    if let error = model.error {
                        Text(error).foregroundStyle(.red).font(.caption).lineLimit(2).help(error)
                    } else {
                        Text(hint).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                if model.isRunning {
                    Button("Pause 3s") { model.pauseForFn() }.disabled(model.isIdle || model.isPaused)
                }
                Button {
                    if model.isRunning { model.stop() } else { model.start() }
                } label: {
                    Label(model.isRunning ? "Stop" : "Start live lighting", systemImage: model.isRunning ? "stop.fill" : "play.fill")
                }.buttonStyle(.borderedProminent).controlSize(.large)
            }.frame(minHeight: 42)
        }
        .padding(.horizontal, 24).padding(.vertical, 20)
        .tint(tint)
    }

    private var hint: String {
        if model.isIdle {
            return model.keepDark ? "Keeping the keys dark until you use your Mac." : "Live effects paused. The keyboard may show its saved effect."
        }
        if effect == .music && !model.isRunning { return "Start to use your Mac’s audio output. The preview uses sample levels." }
        if model.isRunning { return "Pause to use Fn shortcuts. For 2.4 GHz, use a steady backlight." }
        return "Use USB-C or 2.4 GHz. For wireless, use Fn + \\ to select steady lighting."
    }

    @ViewBuilder private var controls: some View {
        HStack(spacing: 12) {
            if effect == .music {
                Picker("Style", selection: $model.scene.music) {
                    ForEach(MusicStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.frame(width: 190)
            }
            if effect == .wave {
                Picker("Color", selection: $alternate) {
                    Text("Start").tag(false)
                    Text("End").tag(true)
                }.pickerStyle(.segmented).frame(width: 170)
            }
            if effect == .spectrum || effect == .wheel {
                LinearGradient(colors: (0...12).map { Self.color(LightScene.rainbow(Double($0) / 12)) },
                               startPoint: .leading, endPoint: .trailing)
                    .frame(height: 10).clipShape(Capsule())
            } else if effect != .music || [.horizontal, .pulse].contains(model.scene.music) {
                palette
            }
            Spacer(minLength: 2)
            if effect == .paint {
                Button("Fill all") { model.scene.painted = Array(repeating: model.scene.primary, count: LightScene.slots) }
                Button("Clear") { model.scene.painted = Array(repeating: 0, count: LightScene.slots) }
            }
            if effect == .wave || effect == .spectrum || effect == .wheel {
                Toggle("Reverse", isOn: $model.scene.reverse)
            }
        }
    }

    private var palette: some View {
        let swatch = alternate && effect == .wave ? $model.scene.secondary : $model.scene.primary
        return HStack(spacing: 9) {
            ForEach([0x33efcb, 0x26b7ff, 0x6761ff, 0xd851fe, 0xff4075, 0xff9740, 0xffdf42, 0xffffff, 0], id: \.self) { value in
                Button { swatch.wrappedValue = value } label: {
                    Circle().fill(Self.color(value)).frame(width: 19, height: 19)
                        .overlay(Circle().stroke(Color.secondary.opacity(0.3)))
                        .overlay(Circle().stroke(swatch.wrappedValue == value ? tint : .clear, lineWidth: 2).padding(-3))
                }.buttonStyle(.plain).accessibilityLabel(String(format: "#%06X", value))
            }
            ColorPicker("Custom color", selection: Binding(get: { Self.color(swatch.wrappedValue) }, set: { color in
                guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
                let bytes = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent].map { Int((min(1, max(0, $0)) * 255).rounded()) }
                swatch.wrappedValue = bytes[0] << 16 | bytes[1] << 8 | bytes[2]
            }), supportsOpacity: false).labelsHidden().frame(width: 40)
        }
    }

    private static func color(_ value: Int) -> Color {
        Color(red: Double(value >> 16) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }

    private func slider(_ label: String, _ value: Binding<Double>, range: ClosedRange<Double> = 0...1) -> some View {
        HStack {
            Slider(value: value, in: range) { Text(label) }
            Text(value.wrappedValue, format: .percent.precision(.fractionLength(0)))
                .monospacedDigit().foregroundStyle(.secondary).frame(width: 43, alignment: .trailing)
        }
    }
}

private struct LightingPreview: View {
    @ObservedObject var model: LightingModel
    @ObservedObject var meter: AudioMeter
    let reduceMotion: Bool

    private static func sample(_ now: Double) -> [Double] {
        (0..<16).map { index -> Double in
            let phase = Double(index) * 0.77 + now * 4.0
            return 0.56 + sin(phase) * 0.32
        }
    }

    var body: some View {
        let scene = model.scene
        let frozen = reduceMotion || scene.effect == .solid || scene.effect == .paint || model.isIdle
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: frozen)) { _ in
            let now = frozen ? 0 : ProcessInfo.processInfo.systemUptime
            let demo = scene.effect == .music && !model.isRunning
            let bands: [Double] = demo ? Self.sample(now) : meter.bands
            let colors = scene.frame(seconds: now, offset: frozen ? 0 : model.phaseOffset, bands: bands)
            KeyboardArt(lights: model.isIdle ? Array(repeating: 0, count: LightScene.slots) : colors,
                        paint: scene.effect == .paint ? { model.paint($0) } : nil)
                .padding(.vertical, 4)
        }
    }
}

import SwiftUI

struct LightingView: View {
    @ObservedObject var model: LightingModel
    let reading: Reading
    @State private var saving = false
    @State private var name = ""
    @State private var alternate = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    private var effect: LightEffect { model.scene.effect }
    private var tint: Color { scheme == .dark ? .mint : Color(red: 0.01, green: 0.48, blue: 0.40) }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Live lighting").font(.system(size: 23, weight: .bold, design: .rounded))
                Spacer()
                PresetMenu(model: model)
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
            HStack(spacing: 8) {
                ForEach(LightingPreset.builtIn) { preset in
                    Button { model.select(preset) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            LinearGradient(colors: preset.swatches.map(Self.color), startPoint: .leading, endPoint: .trailing)
                                .frame(height: 9).clipShape(Capsule())
                            Text(preset.scene.effect == .wheel ? "Rainbow wheel" : preset.name)
                                .font(.system(size: 11, weight: .medium)).lineLimit(1)
                        }
                        .padding(.horizontal, 9).padding(.vertical, 7)
                        .background(Color.secondary.opacity(0.065), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(model.scene == preset.scene ? tint : Color.clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help("Load " + preset.name)
                    .accessibilityAddTraits(model.scene == preset.scene ? .isSelected : [])
                }
            }
            Divider()
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle().fill(model.isRunning ? tint : Color.secondary).frame(width: 7, height: 7)
                        Text(model.isPaused ? "Paused for Fn shortcuts" : model.status).font(.headline)
                    }
                    if !model.isRunning, let hint = reading.transportHint {
                        Text(hint).font(.callout).foregroundStyle(.secondary).lineLimit(3)
                    } else if let error = model.error {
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
                    .disabled(!model.isRunning && !reading.canControlLighting)
            }.frame(minHeight: 42)
        }
        .padding(.horizontal, 24).padding(.vertical, 20)
        .tint(tint)
        .onDisappear { model.finishStroke() }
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
                Label(effect == .wheel ? "Rotate around the center" : "Sweep across the keys",
                      systemImage: effect == .wheel ? "arrow.triangle.2.circlepath" : "arrow.left.and.right")
                    .foregroundStyle(.secondary)
            } else if effect != .music || [.horizontal, .pulse].contains(model.scene.music) {
                palette
            }
            Spacer(minLength: 2)
            if effect == .paint {
                Button { model.undoPaint() } label: { Image(systemName: "arrow.uturn.backward") }
                    .help("Undo paint").accessibilityLabel("Undo paint").disabled(!model.canUndoPaint)
                Button { model.redoPaint() } label: { Image(systemName: "arrow.uturn.forward") }
                    .help("Redo paint").accessibilityLabel("Redo paint").disabled(!model.canRedoPaint)
                Button("Fill all") { model.fill(model.scene.primary) }
                Button("Clear") { model.fill(0) }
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

struct LightingPreview: View {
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
                        paint: scene.effect == .paint ? { model.paint($0) } : nil,
                        finishStroke: model.finishStroke)
                .padding(.vertical, 4)
        }
    }
}

struct PresetMenu: View {
    @ObservedObject var model: LightingModel
    var compact = false
    @State private var deleting: LightingPreset?

    var body: some View {
        Menu {
            if compact {
                ForEach(LightEffect.allCases, id: \.self) { effect in
                    Button { model.scene.effect = effect } label: {
                        Label(effect.rawValue, systemImage: effect == model.scene.effect ? "checkmark" : effect.icon)
                    }
                }
                Divider()
            }
            ForEach(LightingPreset.builtIn) { preset in
                Button(preset.name) { model.select(preset) }
            }
            if !model.presets.isEmpty {
                Divider()
                ForEach(model.presets) { preset in
                    Button(preset.name) { model.select(preset) }
                }
                if !compact {
                    Menu("Delete preset…") {
                        ForEach(model.presets) { preset in
                            Button(preset.name) { deleting = preset }
                        }
                    }
                }
            }
        } label: {
            if compact {
                Label(model.scene.effect.rawValue, systemImage: model.scene.effect.icon)
            } else {
                Text("Presets")
            }
        }
        .fixedSize()
        .accessibilityLabel(compact ? "Lighting effect and presets" : "Presets")
        .alert("Delete this preset?", isPresented: Binding(get: { deleting != nil },
            set: { if !$0 { deleting = nil } }), presenting: deleting) { preset in
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { model.deletePreset(preset.id) }
        } message: { preset in Text("“\(preset.name)” will be removed from this Mac.") }
    }
}

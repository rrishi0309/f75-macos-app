import SwiftUI

struct LightingPreset: Codable, Identifiable {
    var id = UUID()
    let name: String
    let scene: LightScene
    var swatches: [Int] {
        switch scene.effect {
        case .wheel, .spectrum: return (0...6).map { LightScene.rainbow(Double($0) / 6) }
        case .breathe: return [LightScene.mix(0, scene.primary, 0.25), scene.primary]
        default: return [scene.primary, scene.secondary]
        }
    }
    static let builtIn = [
        LightingPreset(name: "Northern lights", scene: LightScene()),
        LightingPreset(name: "Rainbow wheel · Effect 6", scene: LightScene(effect: .wheel)),
        LightingPreset(name: "Sunset", scene: LightScene(primary: 0xffb73e, secondary: 0xf63394)),
        LightingPreset(name: "Deep sea", scene: LightScene(speed: 0.24, primary: 0x0c416a, secondary: 0x00efff)),
        LightingPreset(name: "Candlelight", scene: LightScene(effect: .breathe, speed: 0.2, primary: 0xff9343))
    ]
}

@MainActor
final class LightingModel: ObservableObject {
    @Published var scene: LightScene {
        didSet {
            // Preserve the current animation phase when changing speed or direction.
            if oldValue.rate != scene.rate {
                let now = ProcessInfo.processInfo.systemUptime
                phaseOffset = (phaseOffset + now * (oldValue.rate - scene.rate)).truncatingRemainder(dividingBy: 1)
            }
            save(scene, key: "lighting.scene")
            if oldValue.effect != scene.effect {
                finishStroke()
                if oldValue.effect == .music { meter.stop() }
                if scene.effect == .music && isRunning && !isIdle { meter.start() }
            }
        }
    }
    @Published private(set) var presets: [LightingPreset] {
        didSet { save(presets, key: "lighting.presets") }
    }
    @Published private(set) var isRunning = false
    @Published private(set) var isIdle = false
    @Published private(set) var isPaused = false
    @Published private(set) var status = "Preview"
    @Published private(set) var error: String?
    let meter = AudioMeter()
    private let defaults: UserDefaults
    private var stream: Task<Void, Never>?
    private var pauseUntil = 0.0
    private(set) var phaseOffset = 0.0
    private(set) var keepDark = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let decoder = JSONDecoder()
        let restored = defaults.data(forKey: "lighting.scene").flatMap { try? decoder.decode(LightScene.self, from: $0) }
        scene = restored.flatMap { $0.valid ? $0 : nil } ?? LightScene()
        let saved = defaults.data(forKey: "lighting.presets").flatMap { try? decoder.decode([LightingPreset].self, from: $0) }
        presets = saved?.filter { $0.scene.valid } ?? []
    }

    private func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    func addPreset(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        presets.append(LightingPreset(name: trimmed, scene: scene))
    }

    func deletePreset(_ id: UUID) { presets.removeAll { $0.id == id } }

    private var undoStack: [[Int]] = []
    private var redoStack: [[Int]] = []
    private var painting = false
    var canUndoPaint: Bool { !undoStack.isEmpty }
    var canRedoPaint: Bool { !redoStack.isEmpty }

    private func rememberPaint() {
        if undoStack.count == 32 { undoStack.removeFirst() }
        undoStack.append(scene.painted)
        redoStack.removeAll()
    }

    func select(_ preset: LightingPreset) {
        finishStroke()
        if scene.painted != preset.scene.painted { rememberPaint() }
        scene = preset.scene
    }

    func undoPaint() {
        finishStroke()
        guard let prior = undoStack.popLast() else { return }
        redoStack.append(scene.painted)
        scene.painted = prior
    }

    func redoPaint() {
        finishStroke()
        guard let next = redoStack.popLast() else { return }
        undoStack.append(scene.painted)
        scene.painted = next
    }

    func fill(_ color: Int) {
        finishStroke()
        guard scene.painted.contains(where: { $0 != color }) else { return }
        rememberPaint()
        scene.painted = Array(repeating: color, count: LightScene.slots)
    }

    func finishStroke() { painting = false }

    func paint(_ led: Int) {
        guard scene.painted.indices.contains(led), scene.painted[led] != scene.primary else { return }
        if !painting { rememberPaint(); painting = true }
        scene.painted[led] = scene.primary
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        error = nil
        beginStreaming()
    }

    func stop() {
        stream?.cancel()
        stream = nil
        meter.stop()
        isRunning = false
        isIdle = false
        keepDark = false
        isPaused = false
        pauseUntil = 0
        status = "Preview"
        Task { await LightingHardware.shared.stop() }
    }

    func pauseForFn() {
        guard isRunning, !isIdle else { return }
        isPaused = true
        pauseUntil = ProcessInfo.processInfo.systemUptime + 3
    }

    func setIdle(_ idle: Bool, keepDark: Bool = false) {
        guard isRunning, idle != isIdle || (idle && self.keepDark != keepDark) else { return }
        self.keepDark = idle && keepDark
        isIdle = idle
        stream?.cancel()
        isPaused = false
        pauseUntil = 0
        if idle {
            status = "Idle"
            meter.stop()
            stream = Task {
                guard !Task.isCancelled else { return }
                do {
                    let black = Array(repeating: [UInt8](repeating: 0, count: 3), count: LightScene.slots)
                    repeat {
                        try Task.checkCancellation()
                        _ = try await LightingHardware.shared.send(black)
                        if keepDark { try await Task.sleep(nanoseconds: 400_000_000) }
                    } while keepDark
                    if !Task.isCancelled { await LightingHardware.shared.stop() }
                } catch {
                    if !Task.isCancelled { fail(error.localizedDescription) }
                }
            }
        } else {
            beginStreaming()
        }
    }

    private func fail(_ reason: String) {
        stop()
        error = reason
    }

    private func beginStreaming() {
        status = "Connecting…"
        if scene.effect == .music { meter.start() }
        stream = Task {
            while !Task.isCancelled {
                let now = ProcessInfo.processInfo.systemUptime
                if now < pauseUntil {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                    continue
                }
                if isPaused { isPaused = false }
                if scene.effect == .music, let error = meter.error {
                    fail(error)
                    return
                }
                let frame = scene.frame(seconds: now, offset: phaseOffset, bands: meter.bands)
                do {
                    let link = try await LightingHardware.shared.send(LightScene.payload(frame))
                    guard !Task.isCancelled else { return }
                    let label = link == .usb ? "Live · USB" : "Live · 2.4 GHz"
                    if status != label { status = label }
                    // Wait after each completed frame. A slow device never accumulates a queue.
                    try await Task.sleep(nanoseconds: link == .usb ? 70_000_000 : 105_000_000)
                } catch {
                    if !Task.isCancelled { fail(error.localizedDescription) }
                    return
                }
            }
        }
    }
}

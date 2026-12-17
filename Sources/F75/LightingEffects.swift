import SwiftUI

enum LightEffect: String, CaseIterable, Codable {
    case solid = "Static", breathe = "Breathe", spectrum = "Spectrum", wheel = "Wheel", wave = "Wave", paint = "Per key", music = "Music"

    var icon: String {
        switch self {
        case .solid: return "sun.max"
        case .breathe: return "circle.dotted"
        case .spectrum: return "rainbow"
        case .wheel: return "circle.hexagongrid"
        case .wave: return "water.waves"
        case .paint: return "paintbrush"
        case .music: return "waveform"
        }
    }
}

enum MusicStyle: String, CaseIterable, Codable {
    case horizontal = "Horizontal", heat = "Heat bars", rainbow = "Rainbow bars", pulse = "Pulse"
}

struct LightScene: Codable, Equatable {
    static let slots = 126
    var effect = LightEffect.wave
    var music = MusicStyle.rainbow
    var brightness = 0.92
    var speed = 0.42
    var gain = 1.0
    var reverse = false
    var primary = 0x33efcb
    var secondary = 0x6761ff
    var painted = Array(repeating: 0x173856, count: slots)

    var valid: Bool {
        (0...1).contains(brightness) && (0...1).contains(speed) && (0.1...3).contains(gain)
            && painted.count == Self.slots && (painted + [primary, secondary]).allSatisfy { (0...0xffffff).contains($0) }
    }

    var rate: Double { (0.055 + speed * speed * 0.85) * (reverse ? -1 : 1) }

    // The F75 expects a sparse 21-column × 6-row frame in column-major order.
    func frame(seconds: Double, offset: Double = 0, bands: [Double] = []) -> [Int] {
        let t = seconds * rate + offset
        let tau = Double.pi * 2
        var output = Array(repeating: 0, count: Self.slots)
        for key in KeyboardArt.keys {
            let x = (key.rect.midX - 12) / 276
            let row = key.led % 6
            let hue = t + x * 0.86
            var color = primary
            var level = brightness
            switch effect {
            case .solid: break
            case .paint: color = painted[key.led]
            case .breathe: level *= 0.52 + 0.48 * cos(t * tau)
            case .spectrum: color = Self.rainbow(hue)
            case .wheel:
                let angle = atan2(Double(key.rect.midY - 55), Double(key.rect.midX - 150))
                color = Self.rainbow(angle / tau - t)
            case .wave:
                let phase = x + Double(row) * 0.053 - t
                color = Self.mix(primary, secondary, 0.5 - 0.5 * cos(phase * tau))
            case .music:
                let band = min(15, Int(x * 16))
                let amplitude = music == .pulse ? bands.max() ?? 0 : (bands.indices.contains(band) ? bands[band] : 0)
                let volume = min(1, max(0, amplitude * gain))
                let height = Double(5 - row)
                switch music {
                case .pulse: level *= volume
                case .horizontal: level *= min(1, max(0, volume * 3 - abs(height - 2.5) + 0.5))
                case .rainbow, .heat:
                    level *= min(1, max(0, volume * 6 - height))
                    color = music == .rainbow ? Self.rainbow(x * 0.86) : Self.mix(0xffc730, 0xff2135, height / 5)
                }
            }
            output[key.led] = Self.mix(0, color, level)
        }
        return output
    }

    static func mix(_ a: Int, _ b: Int, _ fraction: Double) -> Int {
        var rgb = 0
        for shift in [16, 8, 0] {
            let start = (a >> shift) & 255
            let end = (b >> shift) & 255
            rgb |= Int((Double(start) + Double(end - start) * fraction).rounded()) << shift
        }
        return rgb
    }

    static func rainbow(_ hue: Double) -> Int {
        let colors = [0xff365e, 0xffca23, 0x43ed73, 0x18dfed, 0x5165ff, 0xe647ed, 0xff365e]
        let index = (hue - floor(hue)) * 6
        let base = min(5, Int(index))
        return mix(colors[base], colors[base + 1], index - Double(base))
    }

    static func payload(_ frame: [Int]) -> [[UInt8]] {
        frame.map { [UInt8($0 >> 16), UInt8(truncatingIfNeeded: $0 >> 8), UInt8(truncatingIfNeeded: $0)] }
    }
}

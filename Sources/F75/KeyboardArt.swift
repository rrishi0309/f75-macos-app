import SwiftUI

/// A top view of the ANSI F75. Positions and key widths are in key units.
struct KeyboardArt: View {
    var lights: [Int] = []
    var paint: ((Int) -> Void)?
    var finishStroke: () -> Void = {}

    struct Key {
        let led: Int
        let rect: CGRect
        let label: String
        let cap: Cap
    }

    static let keys: [Key] = {
        var result: [Key] = []
        let unit: CGFloat = 17.25
        func key(_ x: CGFloat, _ row: Int, _ label: String, _ cap: Cap = .ice, _ width: CGFloat = 1, col: Int? = nil) {
            let rect = CGRect(x: 12 + unit * x, y: row == 0 ? 8 : 27 + CGFloat(row - 1) * 15.25,
                              width: width * unit, height: 15.25)
            let led = (col ?? Int(x)) * 6 + row
            result.append(Key(led: led, rect: rect, label: label, cap: cap))
        }

        key(0, 0, "Esc", .mint)
        for i in 0..<12 {
            let group = i / 4
            key(2 + CGFloat(i) + CGFloat(group) * 0.3, 0, "F\(i + 1)", group == 1 ? .blue : .ice)
        }
        for (row, start, keys) in [(1, 0.0, "`1234567890-="), (2, 1.5, "QWERTYUIOP[]"),
                                   (3, 1.75, "ASDFGHJKL;'"), (4, 2.25, "ZXCVBNM,./")] {
            for (index, letter) in keys.enumerated() {
                key(CGFloat(start) + CGFloat(index), row, String(letter), col: index + (row == 1 ? 0 : 1))
            }
        }
        key(13, 1, "⌫", .navy, 2)
        key(0, 2, "Tab", .blue, 1.5)
        key(13.5, 2, "\\", .ice, 1.5)
        key(0, 3, "Caps", .blue, 1.75)
        key(12.75, 3, "Enter", .mint, 2.25, col: 13)
        key(0, 4, "Shift", .navy, 2.25)
        key(12.25, 4, "Shift", .navy, 1.75, col: 13)
        for (index, label) in ["Del", "PgUp", "PgDn", "End"].enumerated() {
            key(15, index + 1, label, .blue)
        }
        for (index, label) in ["Ctrl", "Win", "Alt"].enumerated() {
            key(CGFloat(index) * 1.25, 5, label, .blue, 1.25)
        }
        key(3.75, 5, "", .navy, 6.25, col: 5)
        key(10, 5, "Fn", .blue, 1.25, col: 9)
        key(11.25, 5, "Ctrl", .blue, 1.25, col: 10)
        key(14, 4, "↑", .navy)
        key(13, 5, "←", .navy)
        key(14, 5, "↓", .navy)
        key(15, 5, "→", .navy)
        return result
    }()

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 300, size.height / 115)
            context.translateBy(x: (size.width - 300 * scale) / 2, y: (size.height - 115 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            Self.draw(in: &context, lights: lights)
        }
        .overlay {
            if let paint {
                GeometryReader { proxy in
                    let scale = min(proxy.size.width / 300, proxy.size.height / 115)
                    let offsetX = (proxy.size.width - 300 * scale) / 2
                    let offsetY = (proxy.size.height - 115 * scale) / 2
                    Color.clear.contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                            let point = CGPoint(x: (drag.location.x - offsetX) / scale,
                                                y: (drag.location.y - offsetY) / scale)
                            if let key = Self.keys.first(where: { $0.rect.contains(point) }) {
                                paint(key.led)
                            }
                        }.onEnded { _ in finishStroke() })
                        .accessibilityChildren {
                            ForEach(Self.keys, id: \.led) { key in
                                Button("Paint " + (key.label.isEmpty ? "Space" : key.label)) { paint(key.led); finishStroke() }
                            }
                        }
                }
            }
        }
        .accessibilityHidden(paint == nil)
    }

    enum Cap {
        case ice, blue, navy, mint

        var colors: (top: Color, face: Color, edge: Color, ink: Color) {
            switch self {
            case .ice:  return (rgb(0xffffff), rgb(0xe8edf2), rgb(0xadb9c5), rgb(0x25384c))
            case .blue: return (rgb(0xd2e4f4), rgb(0xacc7e2), rgb(0x708fae), rgb(0x203349))
            case .navy: return (rgb(0x455970), rgb(0x26384f), rgb(0x142033), rgb(0xecf5ff))
            case .mint: return (rgb(0x87f6dc), rgb(0x39d6b8), rgb(0x16947d), rgb(0x0a413e))
            }
        }
    }

    private static func rgb(_ hex: Int) -> Color {
        Color(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }

    private static func draw(in context: inout GraphicsContext, lights: [Int]) {
        func rounded(_ rect: CGRect, _ radius: CGFloat) -> Path {
            Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
        }
        func gradient(_ rect: CGRect, _ colors: Color...) -> GraphicsContext.Shading {
            .linearGradient(Gradient(colors: colors),
                            startPoint: CGPoint(x: 0, y: rect.minY),
                            endPoint: CGPoint(x: 0, y: rect.maxY))
        }

        let body = CGRect(x: 6, y: 2.5, width: 288, height: 105)
        let plate = body.insetBy(dx: 2, dy: 2)
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: rgb(0x101f32).opacity(0.32), radius: 3, y: 2))
            layer.fill(rounded(body.offsetBy(dx: 0, dy: 2.5), 7), with: .color(rgb(0x8395a9)))
        }
        context.fill(rounded(body, 7), with: gradient(body, .white, rgb(0xc1ccda)))
        context.stroke(rounded(body, 7), with: .color(rgb(0x7c8ea3).opacity(0.6)), lineWidth: 0.5)
        context.fill(rounded(plate, 5), with: gradient(plate, rgb(0xd0dbe5), rgb(0xe6edf3)))
        context.stroke(rounded(plate, 5), with: .color(.white.opacity(0.6)), lineWidth: 0.6)

        for key in keys {
            let slot = key.rect
            let label = key.label
            let base = slot.insetBy(dx: 0.5, dy: 0.5)
            let face = base.insetBy(dx: 1.05, dy: 1.1).offsetBy(dx: 0, dy: -0.6)
            var colors = key.cap.colors
            if lights.indices.contains(key.led) {
                let value = lights[key.led]
                let color = rgb(value)
                let dark = (value >> 16) * 3 + ((value >> 8) & 255) * 6 + (value & 255) < 1300
                colors = (color, color.opacity(0.85), color.opacity(0.5), dark ? .white : rgb(0x102335))
            }
            context.fill(rounded(slot.insetBy(dx: -0.15, dy: -0.15), 2.1), with: .color(rgb(0x3d4a59)))
            context.fill(rounded(base, 1.9), with: gradient(base, colors.top, colors.edge, colors.edge))
            context.fill(rounded(face, 1.65), with: gradient(face, colors.top, colors.face))
            context.stroke(rounded(face, 1.65), with: .color(.white.opacity(0.25)), lineWidth: 0.35)
            guard !label.isEmpty else { continue }
            let size: CGFloat = label.count == 1 ? 6.2 : (label.count >= 4 && slot.width < 18 ? 4.1 : 4.85)
            let legend = Text(label).font(.system(size: size, weight: .semibold)).foregroundColor(colors.ink)
            context.draw(legend, at: CGPoint(x: face.midX, y: face.midY))
        }

        let indicator = CGRect(x: 36.9, y: 10, width: 1.9, height: 11.25)
        context.fill(rounded(indicator.insetBy(dx: -0.65, dy: -0.65), 1.5), with: .color(rgb(0x405164)))
        context.fill(rounded(indicator, 1), with: gradient(indicator, rgb(0x86ffea), rgb(0x11d4ab)))

        let dial = CGRect(x: 271.4, y: 6.5, width: 17.5, height: 17.5)
        context.fill(Path(ellipseIn: dial.offsetBy(dx: 0, dy: 0.8)), with: .color(rgb(0x29384a)))
        context.fill(Path(ellipseIn: dial), with: gradient(dial, .white, rgb(0x7890a3), rgb(0x495c72)))
        let center = CGPoint(x: dial.midX, y: dial.midY)
        let metal: [Color] = [rgb(0xaabbcb), .white, rgb(0x849aae), rgb(0xe7eff6), rgb(0xaabbcb)]
        context.fill(Path(ellipseIn: dial.insetBy(dx: 1.4, dy: 1.4)),
                     with: .conicGradient(Gradient(colors: metal), center: center))
        context.stroke(Path(ellipseIn: dial.insetBy(dx: 1.4, dy: 1.4)), with: .color(.white), lineWidth: 0.5)

    }
}

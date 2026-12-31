import AppKit

extension Theme {
    var originalColor: Int { palette(self == .night).side }

    func palette(_ dark: Bool, color: Int?) -> Palette {
        guard let color, color != originalColor else { return palette(dark) }
        if let preset = PaperColor.presets.first(where: { $0.rgb == color }) {
            return dark ? preset.dark : preset.light
        }
        return ColorSample(color).palette(dark)
    }
}

extension Prefs {
    /// 颜色跟着插画保存，原色不存副本，升级后仍可沿用新的默认配色。
    var themeColor: Int {
        get { themeColors[theme.rawValue] ?? theme.originalColor }
        set { themeColors[theme.rawValue] = newValue == theme.originalColor ? nil : newValue }
    }

    func palette(_ dark: Bool, for card: Theme? = nil) -> Palette {
        let target = card ?? theme
        return target.palette(dark, color: themeColors[target.rawValue])
    }
}

/// 名称、顺序和色样与便笺一致。星夜蓝和墨绿用深色外观的纸色作色样。
struct PaperColor: Identifiable {
    let name: String
    let light, dark: Palette
    let rgb: Int
    var id: Int { rgb }

    private init(_ name: String, _ theme: Theme) {
        self.init(name, theme.palette(false), theme.palette(true), night: theme == .night)
    }

    private init(_ name: String, _ light: Palette, _ dark: Palette, night: Bool = false) {
        self.name = name
        self.light = light
        self.dark = dark
        rgb = night ? dark.side : light.side
    }

    static let presets: [PaperColor] = [
        .init("奶油黄", .cat), .init("抹茶绿", .frog), .init("樱花粉", .rabbit),
        .init("晴空蓝", .sea), .init("丁香紫", .moon), .init("星夜蓝", .night),
        .init("米白",
              Palette(side: 0xFFF9EF, page: 0xFFFDF9, ink: 0x47382E, dim: 0x695342, accent: 0x92492D, mark: 0x376658, row: 0xF1E3D1, line: 0xEEDCCA),
              Palette(side: 0x2B2521, page: 0x231F1C, ink: 0xF9EDDF, dim: 0xC7B59F, accent: 0xFFB58F, mark: 0x93D9C0, row: 0x463B32, line: 0x584536)),
        .init("薄荷绿",
              Palette(side: 0xBCF1E9, page: 0xF5FDFB, ink: 0x153F42, dim: 0x385F5B, accent: 0x006357, mark: 0x785188, row: 0xA2DED6, line: 0x9BD8CF),
              Palette(side: 0x122C2D, page: 0x142626, ink: 0xD9F8F2, dim: 0x97C9C2, accent: 0x70E2D1, mark: 0xFFB78C, row: 0x214543, line: 0x27514D)),
        .init("杏橙",
              Palette(side: 0xFFD5AA, page: 0xFFFAF4, ink: 0x58341A, dim: 0x714931, accent: 0x923B16, mark: 0x255E80, row: 0xFCC798, line: 0xEEB47F),
              Palette(side: 0x312219, page: 0x2B1E17, ink: 0xFFE8D0, dim: 0xE3B891, accent: 0xFFB26C, mark: 0x7EDAE6, row: 0x50372A, line: 0x5F4030)),
        .init("墨绿",
              Palette(side: 0xD7E8E3, page: 0xF7FBFA, ink: 0x263334, dim: 0x455D59, accent: 0x205C4E, mark: 0x955022, row: 0xBAD5CF, line: 0xBEDAD4),
              Palette(side: 0x263334, page: 0x1B2627, ink: 0xF4F8E8, dim: 0xB0C6C0, accent: 0x9EE3C9, mark: 0xF1C699, row: 0x394C4C, line: 0x445655), night: true)
    ]
}

/// 在调色板里保留色相（即使明度或饱和度为零），只把最终的 sRGB 值写入设置。
struct ColorSample {
    var hue, saturation, brightness: CGFloat

    init(_ rgb: Int) {
        let color = NSColor(rgb)
        hue = color.hueComponent
        saturation = color.saturationComponent
        brightness = color.brightnessComponent
    }

    static func parse(_ text: String) -> Int? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = value.dropFirst(value.hasPrefix("#") ? 1 : 0)
        guard digits.utf8.count == 6, digits.allSatisfy(\.isHexDigit) else { return nil }
        return Int(digits, radix: 16)
    }

    var rgb: Int { shade(saturation, brightness) }
    var hex: String { String(format: "#%06X", rgb) }

    private func shade(_ s: CGFloat, _ b: CGFloat, offset: CGFloat = 0) -> Int {
        let color = NSColor(hue: (hue + offset).truncatingRemainder(dividingBy: 1), saturation: s, brightness: b, alpha: 1)
        func byte(_ x: CGFloat) -> Int { Int((255 * x).rounded()) }
        return byte(color.redComponent) << 16 | byte(color.greenComponent) << 8 | byte(color.blueComponent)
    }

    // 浅纸色可以直接用作侧栏。过暗或过艳时压低饱和度，浅色侧栏的各通道至少保留 67%。
    func palette(_ dark: Bool) -> Palette {
        let s = saturation, b = brightness
        let level = dark ? min(max(b, 0.10), 0.16 + 0.05 * b) : max(b, 0.81 + 0.08 * b)
        let paper = dark ? min(s, 0.30 + 0.24 * s) : min(s, 0.23 + 0.08 * s, 1 - 0.67 / level)
        let side = shade(paper, level)
        let page = dark ? shade(paper * 0.82, level * 0.80) : shade(paper * 0.17, 0.99 + 0.01 * b)
        let row = dark ? shade(paper * 0.88, level + 0.12) : shade(paper * 1.10, level - 0.05)
        let line = dark ? shade(paper * 0.80, level + 0.15) : shade(paper * 1.16, level - 0.10)

        // 选中行是对比度最低的背景。逐步向白或黑靠拢，保证正文 7:1，次要文字和强调色 4.5:1。
        let background = Self.luminance(row) + 0.05
        func readable(_ saturation: CGFloat, _ brightness: CGFloat, offset: CGFloat = 0, ratio: Double = 4.5) -> Int {
            var s = saturation, b = brightness
            while true {
                let rgb = shade(s, b, offset: offset)
                let foreground = Self.luminance(rgb) + 0.05
                if dark ? foreground >= background * ratio : background >= foreground * ratio { return rgb }
                if dark {
                    if s == 0 && b == 1 { return rgb }
                    s = max(0, s - 0.04)
                    b = min(1, b + 0.03)
                } else {
                    if b == 0 { return rgb }
                    b = max(0, b - 0.03)
                }
            }
        }
        let ink = readable(min(s, dark ? 0.08 : 0.38), dark ? 0.98 : 0.25, ratio: 7)
        let dim = readable(min(s, 0.22), dark ? 0.76 : 0.42)
        let accent = readable(min(s * 3.5, dark ? 0.52 : 0.87), dark ? 0.98 : 0.64)
        let mark = readable(min(s * 3, dark ? 0.46 : 0.78), dark ? 0.96 : 0.60, offset: 0.43)
        return Palette(side: side, page: page, ink: ink, dim: dim, accent: accent, mark: mark, row: row, line: line)
    }

    static func luminance(_ rgb: Int) -> Double {
        func linear(_ byte: Int) -> Double {
            let x = Double(byte & 255) / 255
            return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(rgb >> 16) + 0.7152 * linear(rgb >> 8) + 0.0722 * linear(rgb)
    }
}

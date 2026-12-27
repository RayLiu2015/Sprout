import AppKit
import SwiftUI

extension NSColor {
    convenience init(_ hex: Int) {
        self.init(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}
extension Color {
    init(_ hex: Int) { self.init(nsColor: NSColor(hex)) }
}

struct Palette {
    let side, page, ink, dim, accent, mark, row, line: Int
}

enum Theme: String, Codable, CaseIterable, Identifiable {
    case field, sea, cat, night, pixel, plain
    var id: String { rawValue }
    private var row: Int { Theme.allCases.firstIndex(of: self)! }
    var name: String { ["芒种", "海盐", "猫窝", "夜航", "像素", "素纸"][row] }

    func palette(_ dark: Bool) -> Palette {
        func p(_ v: [Int]) -> Palette {
            Palette(side: v[0], page: v[1], ink: v[2], dim: v[3], accent: v[4], mark: v[5], row: v[6], line: v[7])
        }
        let light = [
            [0xE3ECD6, 0xFBFCF6, 0x23301F, 0x55644B, 0x35752F, 0x8F6207, 0xC9DBB3, 0xD0DDBC],
            [0xD8E7EE, 0xF8FBFD, 0x17303F, 0x496573, 0x14698F, 0xB8451F, 0xB9D5E2, 0xC5D9E3],
            [0xF2E3E6, 0xFFFBFB, 0x3B2430, 0x76555F, 0xA83C60, 0x9E5210, 0xE6C8CF, 0xE8D1D6],
            [0xE1DFF2, 0xFBFAFE, 0x25213F, 0x5D577F, 0x5443C0, 0x935408, 0xCAC5E9, 0xD1CDE9],
            [0xE4E6EC, 0xFCFCFD, 0x1A1C2C, 0x535D75, 0xB13E53, 0x3B5DC9, 0xC6CCDA, 0xD0D4DE],
            [0xF0F0F1, 0xFFFFFF, 0x1D1D1F, 0x636368, 0x0B62C9, 0x8A5A00, 0xDCDCDF, 0xE1E1E3]
        ]
        let night = [
            [0x14201A, 0x1A2821, 0xDFEAD8, 0x93A992, 0x8FD07A, 0xF0C34E, 0x29402F, 0x26382D],
            [0x0E1C2A, 0x132536, 0xDCEAF3, 0x8BA6B9, 0x6CC4EC, 0xFF9D7A, 0x1E3B52, 0x1D3347],
            [0x221826, 0x2A1F30, 0xF0E2EA, 0xB49AAC, 0xF59DB7, 0xF5B267, 0x43304A, 0x3A2A41],
            [0x0F1028, 0x161733, 0xE4E3F7, 0x9A98C2, 0xA79BFF, 0xFFC766, 0x2B2B5C, 0x25264E],
            [0x1A1C2C, 0x212438, 0xF4F4F4, 0x98A4C1, 0xFFCD75, 0x73EFF7, 0x333C57, 0x2D324B],
            [0x1B1B1D, 0x232325, 0xE6E6E8, 0x9C9CA2, 0x78B2FF, 0xE5B567, 0x38383C, 0x323236]
        ]
        return p((dark ? night : light)[row])
    }

    /// 0 没写、1 开了头、2 起步、3 写了不少、4 满格
    static func stage(_ written: Int) -> Int { [1, 120, 400, 1000].filter { written >= $0 }.count }

    func mood(_ stage: Int) -> String {
        switch self {
        case .field: return ["田里还空着", "冒芽了", "长高了一截", "抽穗了", "熟了，可以收工"][stage]
        case .sea: return ["海面很静", "有条鲸鱼露了背", "鲸鱼探出头了", "鲸鱼在喷水", "灯塔也亮了"][stage]
        case .cat: return ["猫还在睡", "猫睁了一只眼", "猫坐起来了", "猫叼来了毛线球", "猫很满意"][stage]
        case .night: return ["火箭在检修", "点火", "升空", "出大气层了", "到站"][stage]
        case .pixel: return ["按 ⌘N 开始", "第 1 枚金币", "第 2 枚金币", "第 3 枚金币", "通关"][stage]
        case .plain: return ""
        }
    }
}

enum Look: String, Codable, CaseIterable {
    case system, light, dark
    var label: String { ["system": "跟随系统", "light": "浅色", "dark": "深色"][rawValue]! }
}

enum Face: String, Codable, CaseIterable {
    case system, mono, round, serif
    var label: String { ["system": "系统", "mono": "等宽", "round": "圆体", "serif": "宋体"][rawValue]! }
    func font(_ size: CGFloat) -> NSFont {
        let base = NSFont.systemFont(ofSize: size)
        switch self {
        case .system: return base
        case .mono: return .monospacedSystemFont(ofSize: size, weight: .regular)
        case .round: return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
        case .serif: return NSFont(name: "Songti SC", size: size) ?? base
        }
    }
    /// 界面用的同款字体
    func ui(_ size: CGFloat, _ weight: Font.Weight) -> Font {
        switch self {
        case .system: return .system(size: size, weight: weight)
        case .mono: return .system(size: size, weight: weight, design: .monospaced)
        case .round: return .system(size: size, weight: weight, design: .rounded)
        case .serif: return .custom("Songti SC", fixedSize: size).weight(weight)
        }
    }
    /// 界面文字随正文字号变化，17 号时为 1。幅度比正文缓，避免正文很大时侧栏放不下几个字
    static func scale(_ fontSize: Double) -> CGFloat { min(1.6, max(0.88, 1 + (fontSize - 17) * 0.045)) }
}

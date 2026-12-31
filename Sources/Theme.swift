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

struct Palette: Equatable {
    let side, page, ink, dim, accent, mark, row, line: Int
}

enum Theme: String, Codable, CaseIterable, Identifiable {
    // 前两排与便笺顺序一致。保留 cat、sea、night 的存储标识，升级时沿用选择。
    case cat, frog, rabbit, sea, moon, night
    case field, pixel, plain
    var id: String { rawValue }

    var name: String {
        switch self {
        case .cat: return "蓝猫"
        case .frog: return "荷塘"
        case .rabbit: return "花见"
        case .sea: return "小鲸鱼"
        case .moon: return "好梦"
        case .night: return "星际"
        case .field: return "芒种"
        case .pixel: return "像素"
        case .plain: return "素纸"
        }
    }

    /// 侧栏沿用便笺的纸色，长文区降低底色饱和度。星际的原色用在深色外观。
    func palette(_ dark: Bool) -> Palette {
        func p(_ side: Int, _ page: Int, _ ink: Int, _ dim: Int, _ accent: Int, _ mark: Int, _ row: Int, _ line: Int) -> Palette {
            Palette(side: side, page: page, ink: ink, dim: dim, accent: accent, mark: mark, row: row, line: line)
        }
        switch self {
        case .cat:
            return dark
                ? p(0x29231E, 0x241F1B, 0xFFECC7, 0xC7B49A, 0xFFC577, 0x91CCE7, 0x44352A, 0x4D3C2C)
                : p(0xFFF0BD, 0xFFFDF6, 0x503416, 0x715736, 0x994413, 0x226887, 0xF4D99C, 0xEBD496)
        case .frog:
            return dark
                ? p(0x14271F, 0x192F27, 0xE3F2D6, 0xA1BCA7, 0xA6DB7A, 0xFECB78, 0x2C493B, 0x2D493E)
                : p(0xDCEDCF, 0xF9FDF7, 0x233F30, 0x486047, 0x286438, 0x99551A, 0xC2E0B5, 0xBED9B1)
        case .rabbit:
            return dark
                ? p(0x2B1D27, 0x332430, 0xFBE9E5, 0xD1A2AB, 0xF9A1AD, 0xF6C38A, 0x502F40, 0x543345)
                : p(0xFFE2DE, 0xFFFBFA, 0x63343C, 0x795056, 0x963451, 0x7A549C, 0xF9CFCA, 0xEDC3C1)
        case .sea:
            return dark
                ? p(0x0E1C2A, 0x132536, 0xDCEAF3, 0x8BA6B9, 0x6CC4EC, 0xFF9D7A, 0x1E3B52, 0x1D3347)
                : p(0xD8EEFF, 0xF8FCFF, 0x203D5E, 0x3C5C73, 0x165E91, 0x9D4B22, 0xBBDDF7, 0xBEDAF0)
        case .moon:
            return dark
                ? p(0x261E38, 0x2C2440, 0xF2EAFE, 0xBFA9DC, 0xC7A5FF, 0xFFD491, 0x443559, 0x48365F)
                : p(0xEAE0FF, 0xFCF9FF, 0x403257, 0x5E4F76, 0x674197, 0xA14E30, 0xDAC9F6, 0xD6C6F1)
        case .night:
            return dark
                ? p(0x272745, 0x1E1E38, 0xF8F3FF, 0xADAED5, 0xFFC878, 0xABA4FF, 0x363760, 0x414266)
                : p(0xDFE4F8, 0xF9F9FF, 0x25213F, 0x505779, 0x4D45AD, 0x985123, 0xC7D0F1, 0xC6CFED)
        case .field:
            return dark
                ? p(0x14201A, 0x1A2821, 0xDFEAD8, 0x95AB94, 0x8FD07A, 0xF0C34E, 0x29402F, 0x26382D)
                : p(0xEAF1E6, 0xFCFDF9, 0x203429, 0x50634F, 0x276E43, 0x915D0F, 0xCEE4D2, 0xD2DFCE)
        case .pixel:
            return dark
                ? p(0x1A1C2C, 0x212438, 0xF4F4F4, 0x9DA8C4, 0xFFCD75, 0x73EFF7, 0x333C57, 0x2D324B)
                : p(0xE4E6EC, 0xFCFCFD, 0x1A1C2C, 0x505A71, 0x99394D, 0x3B5DC9, 0xCED2DE, 0xD0D4DE)
        case .plain:
            return dark
                ? p(0x191B1F, 0x222428, 0xE8EAEF, 0xA7AFBD, 0x83BAFF, 0xEBC07B, 0x293C55, 0x35383F)
                : p(0xF5F6F8, 0xFFFFFF, 0x20232B, 0x585F6D, 0x075FC5, 0x8A5A00, 0xDBEAFE, 0xE1E4EA)
        }
    }

    /// 0 没写、1 开了头、2 起步、3 写了不少、4 满格
    static func stage(_ written: Int) -> Int { [1, 120, 400, 1000].filter { written >= $0 }.count }

    func mood(_ stage: Int) -> String {
        switch self {
        case .cat: return ["蓝猫睡着了", "开始打呼噜", "毛线球滚来了", "睡得正香", "做了个好梦"][stage]
        case .frog: return ["小蛙在等雨", "荷叶上有露珠", "蜻蜓飞来了", "荷花开了", "满塘荷花"][stage]
        case .rabbit: return ["兔子在等春天", "耳边开了花", "找到胡萝卜了", "蝴蝶飞来了", "花瓣漫天飞"][stage]
        case .sea: return ["小鲸鱼在听海", "冒出小气泡", "游到灯塔边", "鲸鱼在喷水", "灯塔也亮了"][stage]
        case .moon: return ["月亮升起来了", "一颗星星", "云朵飘来了", "星星亮起来了", "枕着云入梦"][stage]
        case .night: return ["火箭在检修", "点火", "升空", "飞向星环", "绕星飞行"][stage]
        case .field: return ["田里还空着", "冒芽了", "长高了一截", "抽穗了", "熟了，可以收工"][stage]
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
    static func scale(_ fontSize: Double) -> CGFloat { min(1.4, max(0.92, 1 + (fontSize - 17) * 0.029)) }
}

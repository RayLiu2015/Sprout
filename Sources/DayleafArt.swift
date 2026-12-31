import SwiftUI

/// 便笺 1.1.2 的六幅矢量小画，沿用 120 × 74 的坐标。预览和侧栏共用路径，
/// 侧栏按写作进度添上毛线球、蜻蜓等小物件，动画仅移动独立部件。
struct DayleafArt {
    private var g: GraphicsContext
    private let dark: Bool
    private let stage: Int
    private let time: Double

    static func draw(
        _ theme: Theme, in context: GraphicsContext, at center: CGPoint,
        height: CGFloat, dark: Bool, stage: Int = 3, time: Double = 0
    ) {
        var art = DayleafArt(g: context, dark: dark, stage: stage, time: time)
        let scale = height / 74
        art.g.translateBy(x: center.x, y: center.y)
        art.g.scaleBy(x: scale, y: scale)
        art.g.translateBy(x: -60, y: -37)
        switch theme {
        case .cat: art.cat()
        case .frog: art.frog()
        case .rabbit: art.rabbit()
        case .sea: art.whale()
        case .moon: art.moon()
        case .night: art.planet()
        case .field, .pixel, .plain: break
        }
    }

    private let eye = 0x543325
    private let blush = 0xFF9485

    private func paint(_ shape: Path, _ fill: Int?, _ outline: Int?, _ width: CGFloat) {
        if let fill { g.fill(shape, with: .color(Color(fill))) }
        if let outline {
            g.stroke(
                shape, with: .color(Color(outline)),
                style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
    }

    private func ellipse(
        _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Int,
        _ stroke: Int? = nil, _ angle: CGFloat = 0
    ) {
        let shape = Path(ellipseIn: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
        let transform = CGAffineTransform(translationX: x + w / 2, y: y + h / 2).rotated(by: angle * .pi / 180)
        paint(shape.applying(transform), color, stroke, 1.6)
    }

    // 每段两个数表示端点，六个数表示三次贝塞尔曲线，空数组闭合轮廓。
    private func path(_ color: Int?, _ stroke: Int?, _ width: CGFloat, _ segments: [[CGFloat]]) {
        let shape = Path { p in
            for (i, a) in segments.enumerated() {
                if i == 0 {
                    p.move(to: CGPoint(x: a[0], y: a[1]))
                } else if a.isEmpty {
                    p.closeSubpath()
                } else if a.count == 2 {
                    p.addLine(to: CGPoint(x: a[0], y: a[1]))
                } else {
                    p.addCurve(
                        to: CGPoint(x: a[4], y: a[5]), control1: CGPoint(x: a[0], y: a[1]),
                        control2: CGPoint(x: a[2], y: a[3]))
                }
            }
        }
        paint(shape, color, stroke, width)
    }

    private func line(_ color: Int, _ width: CGFloat, _ a: [CGFloat], _ b: [CGFloat]) {
        path(nil, color, width, [a, b])
    }
    private func star(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Int = 0xFFAF30) {
        let s = r * (1 + 0.12 * CGFloat(sin(time * 1.6 + Double(x)) * sin(time * 0.7)))
        path(
            color, nil, 0,
            [
                [x, y - s], [x + s * 0.26, y - s * 0.25], [x + s * 0.8, y], [x + s * 0.26, y + s * 0.26],
                [x, y + s], [x - s * 0.26, y + s * 0.26], [x - s * 0.8, y], [x - s * 0.26, y - s * 0.26], [],
            ])
    }
    private func flower(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Int) {
        for i in 0..<5 {
            let a = CGFloat(i) * 2 * .pi / 5
            ellipse(x + r * sin(a) - r * 0.78, y - r * cos(a) - r * 0.86, r * 1.56, r * 1.76, color)
        }
        ellipse(x - r * 0.68, y - r * 0.68, r * 1.36, r * 1.36, 0xFFB537)
    }
    private func smile(_ x: CGFloat, _ y: CGFloat, _ c: Int) {
        line(c, 1.7, [x - 3, y], [x - 2, y + 3, x + 2, y + 3, x + 3, y])
    }

    private mutating func cat() {
        let fur = 0x8794AE
        let shade = 0x687792
        let cheek = 0xB3BFD0
        let ink = 0x31364B
        let rim = dark ? 0xC2D1E9 : 0x3D465D
        let ground = dark ? 0x191D32 : 0xDDAE78
        ellipse(20, 57, 86, 9, ground)
        path(
            fur, rim, 1.85,
            [
                [38, 53], [38, 31, 58, 17, 76, 17], [93, 17, 103, 30, 103, 44],
                [103, 64, 73, 67, 38, 53], [],
            ])
        path(
            shade, nil, 0,
            [
                [60, 55], [64, 36, 82, 27, 97, 39], [108, 48, 97, 62, 74, 62],
                [60, 62], [],
            ])
        let body = g
        g.translateBy(x: 51, y: 42 + 0.55 * CGFloat(sin(time * 1.8)))
        g.rotate(by: .degrees(-10))
        g.scaleBy(x: 0.95, y: 0.95)
        g.translateBy(x: -51, y: -39)
        path(
            fur, rim, 1.85,
            [
                [28, 30], [26, 21, 27, 12, 31, 11], [35, 10, 40, 15, 43, 18],
                [48, 16, 54, 16, 59, 18], [62, 15, 67, 10, 71, 11], [75, 12, 76, 21, 74, 30],
                [82, 48, 71, 60, 51, 60], [31, 60, 20, 48, 28, 30], [],
            ])
        path(
            0xE5A4A5, nil, 0,
            [
                [31, 26], [30, 20, 30, 15, 32, 15], [34, 15, 37, 17, 39, 20],
                [36, 21, 33, 24, 31, 26], [],
            ])
        path(
            0xE5A4A5, nil, 0,
            [
                [71, 26], [72, 20, 72, 15, 70, 15], [68, 15, 65, 17, 63, 20],
                [66, 21, 69, 24, 71, 26], [],
            ])
        path(
            0x7685A1, nil, 0,
            [
                [27.2, 43], [30, 59, 72, 59, 74.8, 43],
                [73, 54, 64, 59, 51, 59], [38, 59, 29, 54, 27.2, 43], [],
            ])
        for x: CGFloat in [39.5, 62.5] {
            line(ink, 2.2, [x - 5, 37.5], [x - 3.6, 41.7, x + 3.6, 41.7, x + 5, 37.5])
        }
        ellipse(31, 42.6, 7.3, 3.6, 0xDFACAD)
        ellipse(63.7, 42.6, 7.3, 3.6, 0xDFACAD)
        ellipse(38, 42.5, 15.5, 12.5, cheek)
        ellipse(48.5, 42.5, 15.5, 12.5, cheek)
        path(
            ink, nil, 0,
            [
                [48, 44], [48, 42, 54, 42, 54, 44], [54, 45.5, 51, 47, 51, 47],
                [51, 47, 48, 45.5, 48, 44], [],
            ])
        line(ink, 1.45, [51, 46.5], [50.4, 49.3, 47.1, 49.8, 45.3, 48.2])
        line(ink, 1.45, [51, 46.5], [51.6, 49.3, 54.9, 49.8, 56.7, 48.2])
        for i: CGFloat in [0, 1] {
            line(ink, 1.05, [35, 47 + i * 3], [24, 46 + i * 6])
            line(ink, 1.05, [67, 47 + i * 3], [78, 46 + i * 6])
        }
        g = body
        let wrap: [[CGFloat]] = [[96, 40], [104, 53, 86, 62, 62, 58]]
        path(nil, rim, 15, wrap)
        path(nil, shade, 11.5, wrap)
        path(nil, 0x96A4BB, 1.8, [[98, 44], [99, 52, 85, 57, 73, 56.5]])
        ellipse(34, 56, 15, 9, fur, rim, 6)
        line(shade, 1.4, [39, 64], [39, 62])
        line(shade, 1.4, [44, 64], [44, 62])

        if stage >= 2 {
            let thread = 0xB64E38
            path(
                nil, dark ? 0xFFB195 : thread, 1.6,
                [
                    [15, 59], [18, 64, 28, 59, 28, 64],
                    [28, 68, 19, 64, 23, 63], [27, 61, 29, 68, 34, 66],
                ])
            ellipse(3, 44, 18, 18, 0xFF9672, dark ? 0xFFC19D : thread)
            line(thread, 1.35, [4, 51], [10, 51, 16, 54, 18, 59])
            line(thread, 1.35, [5, 48], [12, 48, 18, 52, 20, 55])
            line(thread, 1.35, [12, 49], [13, 47, 14, 46, 16, 45])
            line(thread, 1.35, [8, 61], [9, 57, 10, 55, 13, 53])
            line(thread, 1.35, [5, 58], [6, 55, 7, 53, 9, 52])
        }
        guard stage >= 1 else { return }
        g.translateBy(x: 0, y: -1.6 * CGFloat(sin(time * 1.4)))
        let z = dark ? 0xDBE6FF : 0x536689
        path(nil, z, 1.95, [[12, 30], [18, 28], [15, 36], [21, 34]])
        if stage >= 3 {
            path(nil, z, 2.2, [[6, 15], [15, 12], [11, 23], [20, 20]])
        }
    }

    private mutating func frog() {
        let green = 0xA3D864
        let rim = 0x31593A
        ellipse(17, 50, 85, 15, 0x79B879, rim)
        line(rim, 1.5, [33, 58], [18, 58])
        ellipse(35, 32, 49, 28, green, rim)
        ellipse(45, 42, 29, 17, 0xF1F8B6)
        path(
            green, rim, 1.8,
            [
                [35, 35], [32, 17, 48, 14, 53, 24], [57, 23, 63, 23, 67, 24],
                [73, 13, 88, 20, 85, 35], [94, 57, 26, 57, 35, 35], [],
            ])
        for x: CGFloat in [45, 75] {
            ellipse(x - 3, 26, 6, 7, 0x253D25)
            ellipse(x - 2, 27, 2, 2, 0xFFFFFF)
            ellipse(x - 4, 37, 8, 4, blush)
            ellipse(x - 8, 51, 15, 8, green, rim)
        }
        smile(60, 38, rim)
        line(rim, 1.5, [60, 23], [60, 15])
        ellipse(48, 11, 13, 6, 0x73B359, rim, 28)
        ellipse(60, 9, 12, 6, 0x9EDB4F, rim, -34)
        if stage >= 2 {
            let pond = g
            g.translateBy(x: 2.4 * CGFloat(sin(time)), y: 2.8 * CGFloat(sin(2 * time)))
            let wing = 0x4F999A
            let body = 0xAA5637
            ellipse(5, 14, 17, 6.5, 0xF0FFFC, wing, 35)
            ellipse(19, 7, 6, 16, 0xF0FFFC, wing, 1)
            ellipse(5, 22, 15, 5, 0xCAECE9, wing, -5)
            ellipse(22, 23, 5, 14, 0xCAECE9, wing, -34)
            line(body, 3.5, [6, 39], [25, 20])
            line(0xFF9463, 1.65, [6, 39], [24, 21])
            ellipse(22, 16, 7, 7, 0xFF9A6A, body)
            ellipse(25, 17, 2, 2, 0xFFFFFF)
            g = pond
        }
        if stage >= 1 {
            ellipse(84, 53, 12, 3, 0x508B73)
            ellipse(85, 44, 10, 10, 0x98E6EE, 0x438F98)
            ellipse(87, 45, 4, 3, 0xFFFFFF, nil, -28)
            ellipse(95, 39, 5, 5, 0xC2F4F9, 0x589EAC)
        }
        line(0x61A594, 1.8, [8, 62], [11, 65, 18, 66, 24, 65])
        line(0x61A594, 1.8, [92, 65], [99, 65, 109, 63, 111, 60])
    }

    private mutating func rabbit() {
        let rim = 0x7E4855
        let white = 0xFFF8EE
        ellipse(25, 56, 71, 9, 0xEE9FA5)
        path(
            white, rim, 1.8,
            [
                [41, 31], [26, 4, 49, -4, 55, 26], [59, 25, 62, 25, 65, 26],
                [70, -5, 93, 6, 78, 31], [106, 69, 14, 69, 41, 31], [],
            ])
        ellipse(43, 12, 6, 17, 0xFFB6BE, nil, -23)
        ellipse(71, 12, 6, 17, 0xFFB6BE, nil, 23)
        for x: CGFloat in [49, 70] {
            ellipse(x - 2, 39, 4, 5, eye)
            ellipse(x - 5, 45, 10, 4, 0xFFADAB)
            ellipse(x - 6, 55, 12, 7, white, rim)
        }
        smile(60, 45, rim)
        guard stage >= 1 else { return }
        flower(78, 31, 4.7, 0xFF9AAF)
        guard stage >= 2 else { return }
        let carrot = 0xC4642D
        path(
            0xFFAB51, carrot, 1.55,
            [
                [11, 45], [9, 37, 20, 32, 25, 40],
                [28, 46, 27, 60, 25, 61], [23, 62, 13, 51, 11, 45], [],
            ])
        line(carrot, 1.45, [14, 48], [18, 46])
        line(carrot, 1.45, [22, 50], [26, 48])
        ellipse(6, 29, 12, 5, 0x94BE62, 0x55834D, 43)
        ellipse(13, 25, 6, 13, 0x8FC868, 0x55834D, -4)
        ellipse(16, 28, 6, 11, 0xB7DC73, 0x55834D, 40)
        guard stage >= 3 else { return }
        g.translateBy(x: 101 + 3 * CGFloat(sin(time)), y: 32 + 4 * CGFloat(sin(time * 1.8)))
        g.rotate(by: .degrees(8 * sin(time * 2.2)))
        g.translateBy(x: -101, y: -32)
        let wing = 0x7865AD
        ellipse(90, 22, 9, 14, 0xBFAAFB, wing, -26)
        ellipse(101, 24, 9, 14, 0xCDBBFF, wing, 44)
        ellipse(92, 33, 8, 8, 0xE1D1FB, wing)
        ellipse(100, 35, 7, 7, 0xE1D1FB, wing)
        line(0x694E77, 2.6, [101, 30], [98, 39])
        line(0x694E77, 1.25, [101, 31], [101, 25, 102, 23, 103, 22])
        line(0x694E77, 1.25, [101, 31], [104, 27, 105, 25, 109, 24])
        ellipse(102, 21, 2.4, 2.4, 0x694E77)
        ellipse(108, 23, 2.4, 2.4, 0x694E77)
        ellipse(93, 25, 3, 3, 0xFFF7FF)
        ellipse(105, 28, 3, 3, 0xFFF7FF)
    }

    private func whale() {
        let blue = 0x66B4EE
        let rim = 0x214C75
        path(
            blue, rim, 1.8,
            [
                [18, 47], [17, 21, 53, 14, 68, 37], [76, 48, 88, 47, 90, 35],
                [78, 33, 79, 20, 79, 20], [88, 19, 96, 25, 96, 31],
                [100, 22, 111, 23, 111, 23], [111, 36, 102, 39, 98, 39],
                [96, 66, 21, 74, 18, 47], [],
            ])
        path(0xF2FCFF, nil, 0, [[21, 51], [36, 56, 68, 53, 81, 51], [68, 63, 29, 68, 21, 51], []])
        ellipse(34, 39, 5, 6, 0x163657)
        ellipse(35, 40, 2, 2, 0xFFFFFF)
        ellipse(38, 46, 9, 4, blush)
        smile(26, 46, rim)
        path(blue, rim, 1.5, [[54, 46], [72, 44, 61, 65, 52, 51]])
        if stage >= 3 {
            let lift = CGFloat(2 * sin(time * 2.1))
            line(0x409ED9, 3, [45, 18], [44, 8 + lift, 38, 8 + lift, 36, 11 + lift])
            line(0x409ED9, 3, [49, 18], [51, 8 + lift, 58, 10 + lift, 58, 12 + lift])
        }
        if stage >= 1 {
            for (x, y, r): (CGFloat, CGFloat, CGFloat) in [(21, 19, 4), (12, 27, 2), (68, 21, 2), (102, 53, 3)] {
                ellipse(x - r, y - r, 2 * r, 2 * r, 0xFAFEFF, 0x82C6E9)
            }
        }
        let wave = dark ? 0x80D3F0 : 0x499ECE
        line(wave, 2, [6, 60], [9, 63, 14, 63, 17, 60])
        line(wave, 2, [17, 60], [19, 63, 23, 63, 25, 62])
        line(wave, 2, [76, 64], [80, 66, 84, 65, 87, 62])
        line(wave, 2, [87, 62], [90, 65, 95, 65, 99, 62])
    }

    private func moon() {
        path(
            0xFFD67A, 0x80546D, 1.8,
            [
                [62, 9], [25, 8, 26, 64, 62, 62], [79, 61, 88, 49, 87, 39],
                [66, 50, 49, 28, 62, 9], [],
            ])
        smile(48, 37, eye)
        ellipse(41, 41, 8, 4, blush)
        if stage >= 2 {
            for (x, y, r): (CGFloat, CGFloat, CGFloat) in [
                (17, 52, 8), (29, 46, 13), (42, 52, 9), (78, 55, 7), (88, 50, 11), (100, 54, 7),
            ] {
                ellipse(x - r, y - r, 2 * r, 2 * r, 0xFFF9FA)
            }
        }
        if stage >= 1 { star(76, 21, 10) }
        guard stage >= 3 else { return }
        star(102, 32, 5)
        star(27, 17, 5)
        star(57, 64, 4, 0xBA91F2)
        star(14, 32, 4, 0xFFFFFF)
    }

    private func planet() {
        let edge = dark ? 0xFFE1A0 : 0x724327
        ellipse(37, 12, 49, 49, 0xF49980, edge)
        line(0xFFCB91, 7, [44, 25], [56, 31, 72, 23, 73, 19])
        line(0xCF6C75, 5, [50, 55], [59, 57, 74, 51, 80, 46])
        let ring: [[CGFloat]] = [[35, 35], [7, 56, 28, 58, 64, 44], [99, 31, 113, 15, 87, 21]]
        path(nil, edge, 6, ring)
        path(nil, 0xFFE99F, 3, ring)
        star(22, 18, 6, 0xFFDD89)
        star(95, 52, 7, 0xFFF6D5)
        star(13, 56, 4, 0xF98C92)
        star(87, 9, 3, 0xFFF6D5)
        ellipse(102, 36, 5, 5, 0xACB2F6)
        ellipse(28, 28, 3, 3, 0xFFCC82)
        ellipse(42, 64, 3, 3, 0xF3ABC3)
    }
}

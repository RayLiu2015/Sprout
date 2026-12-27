import SwiftUI

/// 侧栏底部的小场景，随当天写的字数变化。全部用矢量画，没有图片资源。
struct SceneView: View {
    let theme: Theme
    let dark: Bool
    let stage: Int
    var moving = true
    var party: Date?      // 归档时撒一把

    var body: some View {
        TimelineView(Beat(gap: moving ? 0.1 : nil)) { tick in
            Canvas { context, size in
                let now = tick.date
                let t = moving ? now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 7200) : 2.6
                let scene = Scene(g: context, w: size.width, h: size.height, t: t, dark: dark, stage: stage)
                switch theme {
                case .field: scene.field()
                case .sea: scene.sea()
                case .cat: scene.cat()
                case .night: scene.night()
                case .pixel: scene.pixel()
                case .plain: break
                }
                if let party, moving {
                    let age = now.timeIntervalSince(party)
                    if age >= 0, age < 1.6 { scene.celebrate(age / 1.6, theme) }
                }
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// 固定间隔走帧。系统的 .animation 调度会按屏幕刷新率空转，前台多耗电。gap 为空时只画一帧。
private struct Beat: TimelineSchedule {
    let gap: Double?
    func entries(from start: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        guard let gap, mode == .normal else { return AnySequence([start]) }
        return AnySequence(sequence(first: start) { $0.addingTimeInterval(gap) })
    }
}

private struct Scene {
    let g: GraphicsContext
    let w, h: CGFloat
    let t: Double
    let dark: Bool
    let stage: Int

    // MARK: 画笔
    func pick(_ light: Int, _ night: Int) -> Int { dark ? night : light }
    func fill(_ p: Path, _ c: Int, _ a: Double = 1) { g.fill(p, with: .color(Color(c).opacity(a))) }
    func stroke(_ p: Path, _ c: Int, _ width: CGFloat, _ a: Double = 1) {
        g.stroke(p, with: .color(Color(c).opacity(a)), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }
    func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
    }
    func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: Int, _ a: Double = 1) { fill(oval(x, y, r, r), c, a) }
    func curve(_ a: CGPoint, _ control: CGPoint, _ b: CGPoint) -> Path {
        Path { $0.move(to: a); $0.addQuadCurve(to: b, control: control) }
    }
    func poly(_ points: [(CGFloat, CGFloat)]) -> Path {
        Path { p in
            p.move(to: CGPoint(x: points[0].0, y: points[0].1))
            for q in points.dropFirst() { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
            p.closeSubpath()
        }
    }
    func hill(_ y: CGFloat, _ amp: CGFloat, _ length: CGFloat, _ phase: Double) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 0, y: h))
            for x in stride(from: 0, through: w + 4, by: 4) {
                p.addLine(to: CGPoint(x: x, y: y + amp * CGFloat(sin(Double(x / length) * 2 * .pi + phase))))
            }
            p.addLine(to: CGPoint(x: w + 4, y: h))
            p.closeSubpath()
        }
    }
    func moon(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        disc(x, y, r * 1.9, 0xFFE9A8, 0.08)
        let cut = Path { p in
            p.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }.subtracting(oval(x + r * 0.55, y - r * 0.25, r * 0.92, r * 0.92))
        fill(cut, 0xFFE9A8)
    }
    func stars(_ count: Int, below: CGFloat) {
        for i in 0..<count {
            let x = CGFloat((i * 73 + 19) % 101) / 101 * w, y = CGFloat((i * 47 + 11) % 97) / 97 * below
            disc(x, y, i % 3 == 0 ? 1.2 : 0.8, 0xFFFFFF, 0.35 + 0.4 * abs(sin(t * 0.7 + Double(i))))
        }
    }

    // MARK: 芒种
    func field() {
        if dark { stars(14, below: h * 0.45); moon(w - 40, 22, 10) }
        else { disc(w - 42, 26, 21, 0xF2BE3E, 0.22); disc(w - 42, 26, 13, 0xF2BE3E) }
        fill(hill(h * 0.50, 7, w * 0.9, 0.6), pick(0xBFD6A6, 0x1D3527))
        fill(hill(h * 0.60, 5, w * 0.62, 2.4), pick(0x9FC586, 0x25432F))
        fill(hill(h * 0.72, 1.5, w * 1.3, 1), pick(0x7DB069, 0x2C5538))
        fill(hill(h * 0.90, 1, w, 2), pick(0x659B54, 0x234630))
        row(y: h * 0.80, count: max(5, Int(w / 26)), scale: 0.8, shift: 0.1)
        if stage >= 2 { egret(w * 0.27, h * 0.87) }
        row(y: h * 0.97, count: max(5, Int(w / 30)), scale: 1.08, shift: 0.62)
        if dark {
            for i in 0..<7 {
                let d = Double(i), x = w * CGFloat(0.08 + 0.13 * d) + 8 * CGFloat(sin(t * 0.5 + d * 2)), y = h * 0.55 + 12 * CGFloat(cos(t * 0.4 + d * 1.7))
                let glow = max(0, sin(t * 1.1 + d * 1.9))
                disc(x, y, 4, 0xE9F28A, 0.22 * glow); disc(x, y, 1.4, 0xF6FBB4, 0.25 + 0.75 * glow)
            }
        }
    }
    private func row(y: CGFloat, count: Int, scale: CGFloat, shift: Double) {
        for i in 0..<count {
            let x = (CGFloat(i) + 0.5 + CGFloat(sin(Double(i) * 2.3)) * 0.12) * w / CGFloat(count)
            let sway = CGFloat(sin(t * 1.2 + Double(i) * 0.7 + shift * 6)) * (stage > 1 ? 2.4 : 0.8)
            plant(x, y, scale * (0.92 + 0.12 * CGFloat(cos(Double(i) * 1.9))), sway)
        }
    }
    private func plant(_ x: CGFloat, _ y: CGFloat, _ k: CGFloat, _ sway: CGFloat) {
        if stage == 0 { fill(oval(x, y, 5 * k, 2 * k), pick(0x4F7F43, 0x1A3524)); return }
        let green = pick(0x2F6E34, 0x79C06B), gold = pick(0xD69A17, 0xF0C34E)
        if stage == 1 {
            stroke(curve(CGPoint(x: x, y: y), CGPoint(x: x, y: y - 5 * k), CGPoint(x: x + sway, y: y - 8 * k)), green, 1.5)
            for side: CGFloat in [-1, 1] {
                let tip = CGPoint(x: x + side * 6 * k + sway, y: y - 12 * k), root = CGPoint(x: x + sway, y: y - 7 * k)
                fill(Path { p in
                    p.move(to: root)
                    p.addQuadCurve(to: tip, control: CGPoint(x: root.x + side * k, y: tip.y))
                    p.addQuadCurve(to: root, control: CGPoint(x: tip.x, y: root.y + k))
                }, green)
            }
            return
        }
        let tall: CGFloat = (stage == 2 ? 17 : 24) * k
        for (lean, part): (CGFloat, CGFloat) in [(-9, 0.72), (8, 0.8), (-4, 0.95), (3, 1)] {
            stroke(curve(CGPoint(x: x, y: y), CGPoint(x: x + lean * 0.2, y: y - tall * part * 0.8),
                         CGPoint(x: x + lean * k + sway, y: y - tall * part)), stage == 4 && abs(lean) > 7 ? gold : green, 1.5 * k)
        }
        if stage >= 3 {
            let droop: CGFloat = stage == 4 ? 9 : 4
            for i in 0..<5 {
                let f = CGFloat(i) / 4
                fill(oval(x + 3 * k + sway + droop * f * k, y - tall - 2 * k + (f * f * droop - (stage == 3 ? 4 * f : 0)) * k, 2.1 * k, 1.5 * k), gold)
            }
        }
    }
    private func egret(_ x: CGFloat, _ y: CGFloat) {
        let white = pick(0xFFFFFF, 0xE8EDE2), leg = pick(0x3D4A38, 0x93A992)
        let dip = stage == 2 ? CGFloat(max(0, sin(t * 0.45))) * 2 : 0
        stroke(Path { $0.move(to: CGPoint(x: x, y: y - 9)); $0.addLine(to: CGPoint(x: x, y: y)); $0.move(to: CGPoint(x: x + 4, y: y - 9)); $0.addLine(to: CGPoint(x: x + 4, y: y)) }, leg, 1.1)
        fill(Path { p in
            p.move(to: CGPoint(x: x - 5, y: y - 15))
            p.addQuadCurve(to: CGPoint(x: x + 15, y: y - 9), control: CGPoint(x: x + 6, y: y - 22))
            p.addQuadCurve(to: CGPoint(x: x - 5, y: y - 15), control: CGPoint(x: x, y: y - 4))
        }, white)
        stroke(Path { p in
            p.move(to: CGPoint(x: x - 3, y: y - 14))
            p.addCurve(to: CGPoint(x: x - 6, y: y - 29 + dip), control1: CGPoint(x: x - 11, y: y - 19), control2: CGPoint(x: x + 1, y: y - 24))
        }, white, 2.6)
        disc(x - 6.5, y - 29.5 + dip, 2.5, white)
        fill(poly([(x - 8, y - 30.5 + dip), (x - 16, y - 28 + dip), (x - 8, y - 28.4 + dip)]), 0xE8A33A)
        disc(x - 7, y - 30 + dip, 0.6, 0x23301F)
    }

    // MARK: 海盐
    func sea() {
        if dark { stars(18, below: h * 0.5); moon(36, 22, 10) }
        else {
            disc(38, 24, 12, 0xF7B24A)
            cloud(w * 0.5 + 10 * CGFloat(sin(t * 0.08)), 20, 1); cloud(w * 0.24, 40, 0.7)
        }
        let level = h * 0.62
        fill(hill(level - 4, 2.2, 88, t * 0.5), pick(0xA5CEE0, 0x1B4460))
        lighthouse(w - 32, level + 4)
        let rise: [CGFloat] = [70, 24, 15, 9, 6]
        whale(w * 0.40 + 5 * CGFloat(sin(t * 0.3)), level - 26 + rise[stage] + 2 * CGFloat(sin(t * 1.1)))
        fill(hill(level + 9, 2.6, 70, -t * 0.8), pick(0x62A9C8, 0x1C5472))
        fill(hill(level + 21, 2.4, 96, t * 0.7 + 1), pick(0x3486AB, 0x17465F))
        for i in 0..<4 {
            let x = (CGFloat(i) * 0.27 + 0.1) * w + 4 * CGFloat(sin(t * 0.6 + Double(i)))
            stroke(curve(CGPoint(x: x, y: level + 28), CGPoint(x: x + 6, y: level + 25), CGPoint(x: x + 12, y: level + 28)), 0xFFFFFF, 1.3, dark ? 0.18 : 0.5)
        }
    }
    private func cloud(_ x: CGFloat, _ y: CGFloat, _ k: CGFloat) {
        var p = oval(x, y, 16 * k, 5 * k)
        p.addPath(oval(x - 5 * k, y - 4 * k, 7 * k, 6 * k)); p.addPath(oval(x + 5 * k, y - 3 * k, 6 * k, 5 * k))
        g.fill(p, with: .color(.white.opacity(0.85)), style: FillStyle(eoFill: false))
    }
    private func lighthouse(_ x: CGFloat, _ y: CGFloat) {
        if stage == 4 {
            let swing = CGFloat(sin(t * 0.6)) * 10
            fill(poly([(x, y - 47), (0, y - 62 + swing), (0, y - 36 + swing)]), 0xFFE28A, dark ? 0.24 : 0.42)
        }
        fill(oval(x, y + 2, 24, 9), pick(0x5F7A85, 0x24384A))
        fill(poly([(x - 8, y), (x - 5, y - 40), (x + 5, y - 40), (x + 8, y)]), pick(0xFFFFFF, 0xC9D8E2))
        for (a, b): (CGFloat, CGFloat) in [(0.12, 0.34), (0.56, 0.78)] {
            fill(poly([(x - 8 + 3 * a, y - 40 * a), (x - 8 + 3 * b, y - 40 * b), (x + 8 - 3 * b, y - 40 * b), (x + 8 - 3 * a, y - 40 * a)]), pick(0xE4633F, 0xC95A41))
        }
        fill(Path(CGRect(x: x - 4, y: y - 51, width: 8, height: 9)), stage == 4 ? 0xFFD35C : pick(0x9CC3D4, 0x35566C))
        fill(Path(CGRect(x: x - 7, y: y - 42, width: 14, height: 2.4)), pick(0x24485A, 0x0E1C2A))
        fill(poly([(x - 6, y - 51), (x, y - 58), (x + 6, y - 51)]), pick(0x24485A, 0x4B6E84))
    }
    private func whale(_ cx: CGFloat, _ top: CGFloat) {
        let x = cx - 44, y = top
        func q(_ a: CGFloat, _ b: CGFloat) -> CGPoint { CGPoint(x: x + a, y: y + b) }
        let body = Path { p in
            p.move(to: q(2, 28))
            p.addCurve(to: q(40, 5), control1: q(2, 12), control2: q(20, 4))
            p.addCurve(to: q(76, 19), control1: q(58, 6), control2: q(66, 19))
            p.addCurve(to: q(74, 2), control1: q(80, 16), control2: q(76, 8))
            p.addCurve(to: q(87, 9), control1: q(81, 1), control2: q(86, 4))
            p.addCurve(to: q(101, 7), control1: q(90, 5), control2: q(96, 4))
            p.addCurve(to: q(87, 22), control1: q(99, 15), control2: q(94, 20))
            p.addCurve(to: q(40, 47), control1: q(82, 38), control2: q(64, 47))
            p.addCurve(to: q(2, 28), control1: q(16, 47), control2: q(2, 41))
        }
        fill(body, pick(0x2C5F84, 0x5C93B8))
        var inner = g
        inner.clip(to: body)
        inner.fill(oval(x + 26, y + 46, 40, 16), with: .color(Color(pick(0xE4F1F6, 0xCFE2EC))))
        for i in 0..<4 {
            let bx = x + 8 + CGFloat(i) * 9
            inner.stroke(curve(CGPoint(x: bx, y: y + 35), CGPoint(x: bx + 1, y: y + 40), CGPoint(x: bx + 6, y: y + 46)), with: .color(Color(0x7FA9BF).opacity(0.8)), lineWidth: 1)
        }
        let blink = t.truncatingRemainder(dividingBy: 4.3) < 0.16
        if blink { stroke(Path { $0.move(to: q(15, 24)); $0.addLine(to: q(20, 24)) }, 0x10263A, 1.4) }
        else { disc(x + 17.5, y + 24, 2.3, 0x10263A); disc(x + 18.3, y + 23.2, 0.8, 0xFFFFFF) }
        disc(x + 23, y + 29, 2.6, 0xF39A86, 0.75)
        stroke(curve(q(5, 30), q(9, 34), q(15, 31)), 0x10263A, 1.2)
        guard stage >= 3 else { return }
        let puff = CGFloat(0.8 + 0.2 * sin(t * 3)), water = pick(0x5DB4D8, 0x9ADCF5)
        for side: CGFloat in [-1, 1] {
            stroke(Path { p in
                p.move(to: q(34, 4))
                p.addCurve(to: q(34 + side * 11, -7), control1: q(34 + side, -20 * puff), control2: q(34 + side * 10, -20 * puff))
            }, water, 2.2)
        }
        for i in 0..<3 { disc(x + 34 + CGFloat(i - 1) * 9, y - 17 * puff - CGFloat(i % 2) * 3, 1.3, water) }
    }

    // MARK: 猫窝
    func cat() {
        let floor = h * 0.82
        let win = CGRect(x: w - 78, y: 8, width: 60, height: 50)
        fill(Path(roundedRect: win.insetBy(dx: -4, dy: -4), cornerRadius: 5), pick(0xFFFFFF, 0x55405C))
        fill(Path(roundedRect: win, cornerRadius: 2), pick(0xB9DDEC, 0x171D3E))
        if dark {
            for i in 0..<6 { disc(win.minX + 6 + CGFloat(i * 37 % 50), win.minY + 6 + CGFloat(i * 23 % 38), 0.9, 0xFFFFFF, 0.4 + 0.5 * abs(sin(t * 0.8 + Double(i)))) }
            moon(win.maxX - 18, win.minY + 15, 7)
        } else {
            disc(win.maxX - 16, win.minY + 14, 7, 0xF9C04E)
            var inner = g
            inner.clip(to: Path(win))
            inner.fill(oval(win.minX + 16, win.maxY + 6, 34, 18), with: .color(Color(0x93C08A)))
            inner.fill(oval(win.maxX - 4, win.maxY + 8, 28, 16), with: .color(Color(0x7BAF78)))
        }
        let frame = pick(0xFFFFFF, 0x55405C)
        fill(Path(CGRect(x: win.midX - 1.2, y: win.minY, width: 2.4, height: win.height)), frame)
        fill(Path(CGRect(x: win.minX, y: win.midY - 1.2, width: win.width, height: 2.4)), frame)
        fill(Path(CGRect(x: 0, y: floor, width: w, height: h - floor)), pick(0xDDB3BC, 0x3A2941))
        // 窗下的一盆绿萝
        let px = w - 34
        for (dx, dy): (CGFloat, CGFloat) in [(-11, -20), (10, -22), (-4, -27), (6, -14)] {
            stroke(curve(CGPoint(x: px, y: floor - 6), CGPoint(x: px + dx * 0.3, y: floor + dy), CGPoint(x: px + dx, y: floor + dy)), pick(0x5C9A62, 0x5F9A6C), 1.4)
            fill(oval(px + dx, floor + dy, 4.4, 3), pick(0x5C9A62, 0x5F9A6C))
        }
        fill(poly([(px - 9, floor - 9), (px + 9, floor - 9), (px + 6.5, floor + 5), (px - 6.5, floor + 5)]), pick(0xC4623C, 0xA9573B))
        let cx = w * 0.34
        fill(oval(cx, floor + 5, 50, 9), pick(0xB44B6E, 0x8A3E62))
        fill(oval(cx, floor + 2.5, 45, 6), pick(0xD87F9B, 0xAD5B80))
        kitty(cx, floor + 3)
    }
    private func kitty(_ x: CGFloat, _ y: CGFloat) {
        let coat = 0xEE9F4E, stripe = 0xC8702A, cream = 0xFFF1DF, ink = 0x4A2A22
        let sitting = stage >= 2
        let wag = CGFloat(sin(t * (stage >= 3 ? 2.6 : 1.1)))
        // 尾巴
        stroke(Path { p in
            if sitting {
                p.move(to: CGPoint(x: x + 14, y: y - 5))
                p.addCurve(to: CGPoint(x: x + 33 + wag * 4, y: y - 27), control1: CGPoint(x: x + 34, y: y - 2), control2: CGPoint(x: x + 25 + wag * 2, y: y - 18))
            } else {
                p.move(to: CGPoint(x: x + 30, y: y - 8))
                p.addQuadCurve(to: CGPoint(x: x + 2, y: y - 2 + wag), control: CGPoint(x: x + 38, y: y + 5))
            }
        }, stripe, 6)
        let breath = CGFloat(sin(t * 1.4)) * 0.8
        let head: CGPoint
        if sitting {
            fill(Path { p in
                p.move(to: CGPoint(x: x - 17, y: y))
                p.addCurve(to: CGPoint(x: x, y: y - 40), control1: CGPoint(x: x - 20, y: y - 20), control2: CGPoint(x: x - 12, y: y - 40))
                p.addCurve(to: CGPoint(x: x + 19, y: y), control1: CGPoint(x: x + 12, y: y - 40), control2: CGPoint(x: x + 23, y: y - 18))
                p.closeSubpath()
            }, coat)
            fill(oval(x - 2, y - 14, 8.5, 13), cream)
            for i in 0..<2 { stroke(curve(CGPoint(x: x + 18, y: y - 12 - CGFloat(i) * 8), CGPoint(x: x + 14, y: y - 13 - CGFloat(i) * 8), CGPoint(x: x + 11, y: y - 11 - CGFloat(i) * 8)), stripe, 2.2) }
            fill(oval(x - 7, y - 1, 6, 3.4), cream); fill(oval(x + 5, y - 1, 6, 3.4), cream)
            head = CGPoint(x: x - 1, y: y - 45 + breath * 0.5)
        } else {
            fill(oval(x + 4, y - 13 - breath * 0.6, 32, 16 + breath * 0.6), coat)
            for i in 0..<3 { stroke(curve(CGPoint(x: x + 6 + CGFloat(i) * 8, y: y - 28), CGPoint(x: x + 9 + CGFloat(i) * 8, y: y - 24), CGPoint(x: x + 8 + CGFloat(i) * 8, y: y - 19)), stripe, 2.4) }
            head = CGPoint(x: x - 20, y: y - 14 + breath * 0.4)
        }
        let a = head.x, b = head.y
        for side: CGFloat in [-1, 1] {
            fill(poly([(a + side * 15, b - 4), (a + side * 13, b - 20), (a + side * 3, b - 12)]), coat)
            fill(poly([(a + side * 12.6, b - 8), (a + side * 11.6, b - 16), (a + side * 6, b - 11.5)]), 0xF7B8A8)
        }
        fill(oval(a, b, 16.5, 13.5), coat)
        for i in -1...1 { stroke(Path { $0.move(to: CGPoint(x: a + CGFloat(i) * 4.5, y: b - 12.5)); $0.addLine(to: CGPoint(x: a + CGFloat(i) * 4, y: b - 8)) }, stripe, 2) }
        fill(oval(a, b + 5.5, 8, 5.5), cream)
        fill(poly([(a - 1.8, b + 2), (a + 1.8, b + 2), (a, b + 4)]), 0xD9705F)
        stroke(Path { p in
            p.move(to: CGPoint(x: a - 4, y: b + 6)); p.addQuadCurve(to: CGPoint(x: a, y: b + 4.5), control: CGPoint(x: a - 1, y: b + 8))
            p.addQuadCurve(to: CGPoint(x: a + 4, y: b + 6), control: CGPoint(x: a + 1, y: b + 8))
        }, ink, 1.1)
        let blink = t.truncatingRemainder(dividingBy: 3.9) < 0.15
        for side: CGFloat in [-1, 1] {
            let open = stage >= 2 ? !blink : (stage == 1 && side < 0)
            if open && stage < 4 {
                disc(a + side * 7, b - 1, 2.7, ink); disc(a + side * 7 + 0.8, b - 1.9, 0.9, 0xFFFFFF)
            } else {
                let up: CGFloat = stage == 4 ? -3 : 2.4
                stroke(curve(CGPoint(x: a + side * 7 - 3, y: b - 0.5), CGPoint(x: a + side * 7, y: b - 0.5 + up), CGPoint(x: a + side * 7 + 3, y: b - 0.5)), ink, 1.4)
            }
            for i in 0..<2 { stroke(Path { $0.move(to: CGPoint(x: a + side * 11, y: b + 4 + CGFloat(i) * 2.5)); $0.addLine(to: CGPoint(x: a + side * 20, y: b + 3 + CGFloat(i) * 4)) }, dark ? cream : ink, 0.7, 0.55) }
        }
        if stage == 0 {
            for i in 0..<3 {
                let f = CGFloat((t * 0.35 + Double(i) / 3).truncatingRemainder(dividingBy: 1))
                g.draw(Text("z").font(.system(size: 8 + f * 6, weight: .bold, design: .rounded)).foregroundColor(Color(pick(0x8A5A6A, 0xD9B9CB)).opacity(Double(1 - f))),
                       at: CGPoint(x: a + 10 + f * 16, y: b - 18 - f * 20))
            }
        }
        if stage >= 3 {
            let roll = CGFloat(sin(t * 0.9)) * 5, bx = x + 48 + roll, by = y - 5
            disc(bx, by, 9, 0x4F86C6)
            var spin = g
            spin.translateBy(x: bx, y: by); spin.rotate(by: .radians(Double(roll) / 9))
            for i in -1...1 { spin.stroke(curve(CGPoint(x: -8, y: CGFloat(i) * 4), CGPoint(x: 0, y: CGFloat(i) * 4 - 4), CGPoint(x: 8, y: CGFloat(i) * 4)), with: .color(Color(0xCFE1F5)), lineWidth: 1.1) }
            stroke(curve(CGPoint(x: bx + 5, y: by + 8), CGPoint(x: bx + 20, y: by + 12), CGPoint(x: bx + 28, y: by + 5)), 0x4F86C6, 1.3)
        }
        if stage == 4 {
            for i in 0..<3 {
                let f = CGFloat((t * 0.3 + Double(i) / 3).truncatingRemainder(dividingBy: 1))
                fill(heart(a + 24 + CGFloat(i) * 7 + 3 * CGFloat(sin(t + Double(i))), b - 2 - f * 22, 3.6), pick(0xD94F78, 0xF59DB7), Double(1 - f))
            }
        }
    }
    private func heart(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: x, y: y + r))
            p.addCurve(to: CGPoint(x: x, y: y - r * 0.4), control1: CGPoint(x: x - r * 2, y: y - r * 0.4), control2: CGPoint(x: x - r * 0.7, y: y - r * 1.6))
            p.addCurve(to: CGPoint(x: x, y: y + r), control1: CGPoint(x: x + r * 0.7, y: y - r * 1.6), control2: CGPoint(x: x + r * 2, y: y - r * 0.4))
        }
    }

    // MARK: 夜航
    func night() {
        for i in 0..<26 {
            let x = CGFloat((i * 61 + 13) % 103) / 103 * w, y = CGFloat((i * 37 + 7) % 89) / 89 * h * 0.8
            disc(x, y, i % 4 == 0 ? 1.4 : 0.9, pick(0x7466D6, 0xFFFFFF), 0.25 + 0.5 * abs(sin(t * 0.7 + Double(i) * 1.3)))
        }
        let px = w - 46, py: CGFloat = 32
        disc(px, py, 26, pick(0xF2A65A, 0xFFC766), 0.13)
        var ring = g
        ring.translateBy(x: px, y: py); ring.rotate(by: .degrees(-20))
        let oval1 = Path(ellipseIn: CGRect(x: -28, y: -7, width: 56, height: 14))
        ring.stroke(oval1, with: .color(Color(pick(0xC98A3E, 0xD9B37A))), lineWidth: 2.6)
        disc(px, py, 16, pick(0xF2A65A, 0xF0A95B))
        var inner = g
        inner.clip(to: oval(px, py, 16, 16))
        inner.fill(oval(px - 2, py + 7, 18, 3), with: .color(Color(0xDB8238))); inner.fill(oval(px + 3, py - 6, 16, 2.4), with: .color(Color(0xFFD08F)))
        inner.fill(oval(px + 9, py + 5, 14, 20), with: .color(.black.opacity(0.13)))
        ring.clip(to: Path(CGRect(x: -30, y: 1, width: 60, height: 12)))
        ring.stroke(oval1, with: .color(Color(pick(0xC98A3E, 0xD9B37A))), lineWidth: 2.6)
        // 月面
        let ground = h - 16
        fill(oval(w * 0.42, ground + 62, w * 0.75, 64), pick(0xB9B2E3, 0x34356E))
        for (fx, r): (CGFloat, CGFloat) in [(0.12, 6), (0.5, 8), (0.74, 5)] {
            fill(oval(w * fx, ground + 9 + CGFloat(r) * 0.3, r * 1.5, r * 0.45), pick(0xA097D6, 0x27285A))
        }
        let spots: [(CGFloat, CGFloat, Double)] = [(0.26, ground - 14, 0), (0.26, ground - 17, 0), (0.33, h * 0.50, 16), (0.45, h * 0.36, 38), (0, 0, 0)]
        var (fx, y, angle) = spots[stage]
        var x = fx * w
        if stage == 4 {
            let a = t * 0.5
            x = px + 36 * CGFloat(cos(a)) - 6; y = py + 4 + 17 * CGFloat(sin(a))
            angle = a * 180 / .pi + 180
        } else if stage >= 1 { x += CGFloat(sin(t * 20)) * 0.4; y += CGFloat(sin(t * 1.3)) * (stage > 1 ? 2 : 0.4) }
        if stage == 2 || stage == 3 {
            for i in 1...7 {
                let f = CGFloat(i) / 7
                disc(x + (w * 0.26 - x) * f, y + 14 + (ground - y - 14) * (1 - (1 - f) * (1 - f)), 1.4 + f * 2.4, pick(0xFFFFFF, 0x8C88C9), Double(0.7 - f * 0.5))
            }
        }
        if stage <= 1 {
            stroke(Path { p in
                p.move(to: CGPoint(x: x + 14, y: ground + 1)); p.addLine(to: CGPoint(x: x + 14, y: ground - 34))
                for i in 0..<3 { p.move(to: CGPoint(x: x + 14, y: ground - 8 - CGFloat(i) * 11)); p.addLine(to: CGPoint(x: x + 8, y: ground - 8 - CGFloat(i) * 11)) }
            }, pick(0x7F77B8, 0x6A6AAE), 1.8)
        }
        rocket(x, y, angle, stage == 4 ? 0.62 : 1)
    }
    private func rocket(_ x: CGFloat, _ y: CGFloat, _ angle: Double, _ k: CGFloat) {
        var r = g
        r.translateBy(x: x, y: y); r.rotate(by: .degrees(angle)); r.scaleBy(x: k, y: k)
        func f(_ p: Path, _ c: Int) { r.fill(p, with: .color(Color(c))) }
        if stage >= 1 {
            let len = 9 + 4 * CGFloat(abs(sin(t * 17)))
            f(Path { p in p.move(to: CGPoint(x: -4.5, y: 13)); p.addQuadCurve(to: CGPoint(x: 4.5, y: 13), control: CGPoint(x: 0, y: 13 + len * 2)) }, 0xFF8A3C)
            f(Path { p in p.move(to: CGPoint(x: -2.4, y: 13)); p.addQuadCurve(to: CGPoint(x: 2.4, y: 13), control: CGPoint(x: 0, y: 13 + len)) }, 0xFFE27A)
        }
        for side: CGFloat in [-1, 1] {
            f(Path { p in p.move(to: CGPoint(x: side * 5, y: 2)); p.addQuadCurve(to: CGPoint(x: side * 12, y: 15), control: CGPoint(x: side * 12, y: 6)); p.addLine(to: CGPoint(x: side * 5, y: 11)) }, pick(0x5443C0, 0x8576F0))
        }
        let hull = Path { p in
            p.move(to: CGPoint(x: 0, y: -22))
            p.addCurve(to: CGPoint(x: 6, y: 13), control1: CGPoint(x: 9, y: -14), control2: CGPoint(x: 9, y: 4))
            p.addLine(to: CGPoint(x: -6, y: 13))
            p.addCurve(to: CGPoint(x: 0, y: -22), control1: CGPoint(x: -9, y: 4), control2: CGPoint(x: -9, y: -14))
        }
        f(hull, pick(0xFFFFFF, 0xEDEBFA))
        if !dark { r.stroke(hull, with: .color(Color(0x9A91D8)), lineWidth: 0.8) }
        var nose = r
        nose.clip(to: hull)
        nose.fill(Path(CGRect(x: -10, y: -24, width: 20, height: 11)), with: .color(Color(0xE25A6B)))
        f(oval(0, -5, 4.2, 4.2), pick(0x5443C0, 0x5B4BC4)); f(oval(0, -5, 2.8, 2.8), 0x9FDCF5)
    }

    // MARK: 像素
    func pixel() {
        let u: CGFloat = 3, ground = floor((h - 15) / u) * u
        func block(_ x: CGFloat, _ y: CGFloat, _ cw: CGFloat, _ ch: CGFloat, _ c: Int, _ a: Double = 1) { fill(Path(CGRect(x: x, y: y, width: cw * u, height: ch * u)), c, a) }
        func sprite(_ rows: [String], _ x: CGFloat, _ y: CGFloat, _ colors: [Character: Int], _ a: Double = 1) {
            for (j, row) in rows.enumerated() { for (i, ch) in row.enumerated() { if let c = colors[ch] { block(x + CGFloat(i) * u, y + CGFloat(j) * u, 1, 1, c, a) } } }
        }
        func snap(_ v: CGFloat) -> CGFloat { (v / u).rounded(.down) * u }
        if dark { for i in 0..<16 { block(snap(CGFloat((i * 67 + 9) % 101) / 101 * w), snap(CGFloat((i * 43 + 5) % 97) / 97 * h * 0.6), 1, 1, 0x94B0C2, sin(t * 0.8 + Double(i) * 2) > 0 ? 0.9 : 0.3) } }
        for (i, y): (Int, CGFloat) in [(0, 6), (1, 24)] {
            let x = snap(CGFloat((t * 4 + Double(i) * 150).truncatingRemainder(dividingBy: Double(w) + 60)) - 45)
            sprite(["...CCCC....", ".CCCCCCCC..", "CCCCCCCCCCC"], x, y, ["C": pick(0xFFFFFF, 0x333C57)])
        }
        for x in stride(from: 0, to: w, by: 24) { // 远处的山
            let tall = [3, 5, 2, 6, 4, 3, 5, 2, 4, 6, 3][Int(x / 24) % 11]
            for k in 0..<tall { block(x - CGFloat(tall - k) * u, ground - CGFloat(k + 1) * u, CGFloat((tall - k) * 2 + 2), 1, pick(0xC3CCDC, 0x29314B)) }
        }
        for x in stride(from: 0, to: w, by: u * 8) {
            block(x, ground, 8, 1, 0x38B764); block(x, ground + u, 8, 4, pick(0xB86F50, 0x5D275D))
            block(x + u, ground + 2 * u, 3, 1, pick(0x9A5540, 0x431C48)); block(x + 5 * u, ground + 3 * u, 2, 1, pick(0x9A5540, 0x431C48))
        }
        let gap = (w - 70) / 4, coinY = snap(ground - 45)
        for i in 0..<4 {
            let x = snap(18 + gap * (CGFloat(i) + 0.5)), got = i < stage
            let turn = Int(t * 5 + Double(i)) % 4
            let faces = [[".YYYY.", "YWYYYO", "YWYYYO", "YWYYYO", "YWYYYO", ".OOOO."], ["..YY..", ".YWYO.", ".YWYO.", ".YWYO.", ".YWYO.", "..OO.."], ["..YY..", "..YO..", "..YO..", "..YO..", "..YO..", "..OO.."], ["..YY..", ".YWYO.", ".YWYO.", ".YWYO.", ".YWYO.", "..OO.."]]
            if got { sprite(faces[turn], x, coinY + (Int(t * 2 + Double(i)) % 2 == 0 ? 0 : u), ["Y": 0xFFCD75, "W": 0xFFF6D8, "O": 0xEF7D57]) }
            else { sprite([".DDDD.", "D....D", "D....D", "D....D", "D....D", ".DDDD."], x, coinY, ["D": pick(0x94A0B5, 0x566C86)], 0.75) }
        }
        let fx = snap(w - 30) // 旗杆
        block(fx, ground - 14 * u, 1, 14, pick(0x566C86, 0x94B0C2)); block(fx - u, ground - 15 * u, 3, 1, 0xFFCD75)
        let flagY = ground - (stage == 4 ? 13 : 5) * u, wave = Int(t * 3) % 2 == 0
        sprite(wave ? ["RRRRRR", "RRRRR.", "RRRRRR"] : ["RRRRR.", "RRRRRR", "RRRRR."], fx + u, flagY, ["R": 0xB13E53])
        let hop = Int(t * 2.4) % 2 == 0
        let slime = hop ? ["....OOOO....", "..OOLLGGOO..", ".OLLGGGGGGO.", ".OLGGGGGGGO.", "OGGKGGGGKGGO", "OGGKGGGGKGGO", "OGPGGKKGGPGO", "OGGGGGGGGGGO", ".OOOOOOOOOO."]
            : ["............", "............", "...OOOOOO...", ".OOLLGGGGOO.", "OLLGGGGGGGGO", "OGGKGGGGKGGO", "OGPGGKKGGPGO", "OGGGGGGGGGGO", "OOOOOOOOOOOO"]
        let sx = stage == 0 ? CGFloat(6) : 18 + gap * (CGFloat(stage) - 0.5) - 9
        sprite(slime, snap(sx), ground - 9 * u, ["O": 0x257179, "G": 0x38B764, "L": 0xA7F070, "K": 0x1A1C2C, "P": 0xEF7D57])
    }

    // MARK: 归档时撒一把
    func celebrate(_ f: Double, _ theme: Theme) {
        for i in 0..<18 {
            let a = Double(i) * 2.399, speed = 36 + Double(i * 29 % 34)
            let x = w * 0.42 + CGFloat(cos(a) * speed * f * 1.5), y = h * 0.62 - CGFloat(sin(f * .pi) * speed * 0.95) + CGFloat(sin(a)) * 8
            let fade = 1 - f * f
            switch theme {
            case .field: fill(oval(x, y, 3, 1.9), pick(0xD69A17, 0xF0C34E), fade)
            case .sea: stroke(oval(x, y, 2 + CGFloat(i % 3), 2 + CGFloat(i % 3)), pick(0x14698F, 0x9ADCF5), 1.2, fade)
            case .cat: fill(heart(x, y, 3.2), pick(0xD94F78, 0xF59DB7), fade)
            case .night: disc(x, y, 1.6 + CGFloat(i % 2), pick(0xE08A2C, 0xFFC766), fade)
            case .pixel: fill(Path(CGRect(x: (x / 3).rounded() * 3, y: (y / 3).rounded() * 3, width: 3, height: 3)), [0xFFCD75, 0xEF7D57, 0x38B764, 0x41A6F6][i % 4], fade)
            case .plain: break
            }
        }
    }
}

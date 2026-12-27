import AppKit
import SwiftUI

/// 图标：一张草稿纸，底下是田，字行里长出一棵苗
struct Icon: View {
    var body: some View {
        Canvas { g, size in
            let k = size.width / 128
            var c = g
            c.scaleBy(x: k, y: k)
            let plate = Path(roundedRect: CGRect(x: 10, y: 10, width: 108, height: 108), cornerSize: CGSize(width: 25, height: 25), style: .continuous)
            var shadow = c
            shadow.addFilter(.shadow(color: .black.opacity(0.28), radius: 2.5 * k, y: 1.6 * k))
            shadow.fill(plate, with: .color(Color(0xFBFCF6)))
            c.clip(to: plate)
            c.fill(plate, with: .linearGradient(Gradient(colors: [Color(0xFFFFFF), Color(0xE6F0D8)]), startPoint: CGPoint(x: 64, y: 10), endPoint: CGPoint(x: 64, y: 90)))
            func line(_ y: CGFloat, _ from: CGFloat, _ to: CGFloat) {
                c.fill(Path(roundedRect: CGRect(x: from, y: y, width: to - from, height: 5), cornerRadius: 2.5), with: .color(Color(0xB9CDA2)))
            }
            line(30, 26, 58); line(43, 26, 50); line(56, 26, 46)
            func hill(_ y: CGFloat, _ bend: CGFloat, _ color: Int) {
                c.fill(Path { p in
                    p.move(to: CGPoint(x: 0, y: 128)); p.addLine(to: CGPoint(x: 0, y: y))
                    p.addQuadCurve(to: CGPoint(x: 128, y: y - 4), control: CGPoint(x: 64, y: y - bend))
                    p.addLine(to: CGPoint(x: 128, y: 128))
                }, with: .color(Color(color)))
            }
            hill(88, 16, 0x8CBF72); hill(98, 10, 0x5E9A50); hill(110, 5, 0x437C3C)
            let green = GraphicsContext.Shading.color(Color(0x2F6E34))
            c.stroke(Path { p in p.move(to: CGPoint(x: 74, y: 96)); p.addQuadCurve(to: CGPoint(x: 74, y: 52), control: CGPoint(x: 70, y: 74)) }, with: green, style: StrokeStyle(lineWidth: 5, lineCap: .round))
            c.fill(Path { p in
                p.move(to: CGPoint(x: 73, y: 62))
                p.addCurve(to: CGPoint(x: 106, y: 30), control1: CGPoint(x: 74, y: 38), control2: CGPoint(x: 90, y: 30))
                p.addCurve(to: CGPoint(x: 73, y: 62), control1: CGPoint(x: 107, y: 50), control2: CGPoint(x: 94, y: 62))
            }, with: .color(Color(0x4C9A46)))
            c.fill(Path { p in
                p.move(to: CGPoint(x: 72, y: 74))
                p.addCurve(to: CGPoint(x: 46, y: 54), control1: CGPoint(x: 70, y: 58), control2: CGPoint(x: 58, y: 53))
                p.addCurve(to: CGPoint(x: 72, y: 74), control1: CGPoint(x: 47, y: 68), control2: CGPoint(x: 57, y: 76))
            }, with: .color(Color(0xE0A62B)))
        }
    }
}

try MainActor.assumeIsolated {
    let folder = URL(fileURLWithPath: ".build/Sprout.iconset", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for size in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let render = ImageRenderer(content: Icon().frame(width: CGFloat(size), height: CGFloat(size)))
            render.scale = CGFloat(scale)
            let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
            try NSBitmapImageRep(cgImage: render.cgImage!).representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
        }
    }
}

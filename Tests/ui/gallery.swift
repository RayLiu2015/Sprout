import SwiftUI
// 场景总览：行是主题，列是 0–4 阶段，左浅右深
@MainActor func renderScenes(_ path: String) throws {
    let sheet = VStack(spacing: 6) {
        ForEach([Theme.field, .sea, .cat, .night, .pixel]) { theme in
            HStack(spacing: 6) {
                ForEach(0..<10, id: \.self) { i in
                    SceneView(theme: theme, dark: i > 4, stage: i % 5, moving: false).frame(width: 250, height: 104)
                        .background(Color(theme.palette(i > 4).side))
                }
            }
        }
    }.padding(6)
    let render = ImageRenderer(content: sheet)
    render.scale = 1.2
    let image = NSBitmapImageRep(cgImage: render.cgImage!)
    try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

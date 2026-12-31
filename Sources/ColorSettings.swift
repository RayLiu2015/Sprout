import SwiftUI

private let spectrum = (0...6).map { Color(hue: Double($0) / 6, saturation: 1, brightness: 1) }

struct ThemeSwatches: View {
    @EnvironmentObject var model: AppModel
    let customize: () -> Void

    var body: some View {
        let p = model.palette, theme = model.prefs.theme, rgb = model.prefs.themeColor
        let original = rgb == theme.originalColor
        let custom = !original && !PaperColor.presets.contains { $0.rgb == rgb }
        HStack(spacing: 0) {
            Text("主题色")
            Spacer(minLength: 4)
            HStack(spacing: 2) {
                ForEach(PaperColor.presets) { paper in
                    let active = paper.rgb == rgb
                    Button { model.prefs.themeColor = paper.rgb } label: {
                        ZStack {
                            Circle().fill(Color(paper.rgb))
                                .overlay(Circle().strokeBorder(Color(p.ink).opacity(0.24)))
                                .frame(width: 20, height: 20)
                            if active {
                                Circle().strokeBorder(Color(p.accent), lineWidth: 1.5)
                                checkmark(rgb)
                            }
                        }
                        .frame(width: 26, height: 28).contentShape(Rectangle())
                    }
                    .help(paper.name).accessibilityLabel(paper.name)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            Spacer(minLength: 4)
            Button(action: customize) {
                ZStack {
                    Circle().fill(AngularGradient(colors: spectrum, center: .center))
                    Circle().fill(Color(custom ? rgb : p.page)).padding(3)
                    if custom {
                        checkmark(rgb)
                    } else {
                        Image(systemName: "plus").font(.system(size: 11, weight: .bold))
                    }
                }
                .frame(width: 24, height: 24).frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .help("自定主题色（\(ColorSample(rgb).hex)）").accessibilityLabel("自定主题色")
            .accessibilityValue(ColorSample(rgb).hex).accessibilityAddTraits(custom ? .isSelected : [])
            Button { model.prefs.themeColor = theme.originalColor } label: {
                Image(systemName: "arrow.counterclockwise")
                    .frame(width: 26, height: 28).contentShape(Rectangle())
            }
            .padding(.leading, 6).foregroundStyle(Color(p.dim))
            .disabled(original).help("恢复\(theme.name)原色").accessibilityLabel("恢复\(theme.name)原色")
        }
        .buttonStyle(.plain)
    }

    private func checkmark(_ rgb: Int) -> some View {
        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
            .foregroundStyle(ColorSample.luminance(rgb) > 0.18 ? Color.black : Color.white)
    }
}

/// 与九张主题卡和色样等高。拖动只改变本地预览，避免反复存盘和刷新已打开的草稿。
struct ThemeColorEditor: View {
    @EnvironmentObject var model: AppModel
    let theme: Theme
    let finish: (Int?) -> Void
    @State private var sample: ColorSample
    @State private var code: String

    init(theme: Theme, initial: Int, finish: @escaping (Int?) -> Void) {
        self.theme = theme
        self.finish = finish
        let sample = ColorSample(initial)
        _sample = State(initialValue: sample)
        _code = State(initialValue: sample.hex)
    }

    var body: some View {
        let p = model.palette, value = ColorSample.parse(code)
        VStack(spacing: 17) {
            HStack(spacing: 6) {
                Text("\(theme.name) · 自定主题色").font(model.ui(14, .semibold, grow: false))
                Spacer()
                Button { finish(nil) } label: {
                    Text("取消").frame(width: 48, height: 28).contentShape(Rectangle())
                }
                .keyboardShortcut(.cancelAction).foregroundStyle(Color(p.dim))
                Button { finish(value) } label: {
                    Text("应用").fontWeight(.semibold)
                        .frame(width: 58, height: 28)
                        .foregroundStyle(Color(p.page))
                        .background(Color(p.accent), in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                }
                .keyboardShortcut(.defaultAction).disabled(value == nil)
            }
            .buttonStyle(.plain).frame(height: 28)
            HStack(spacing: 16) {
                VStack(spacing: 12) {
                    colorField.frame(height: 170)
                    hueBar.frame(height: 18)
                    HStack(spacing: 9) {
                        RoundedRectangle(cornerRadius: 6).fill(Color(sample.rgb))
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(p.ink).opacity(0.18)))
                            .frame(width: 32, height: 32)
                        TextField("#RRGGBB", text: Binding(get: { code }, set: { entry in
                            code = entry
                            if let rgb = ColorSample.parse(entry) { sample = ColorSample(rgb) }
                        }))
                        .textFieldStyle(.plain).font(.system(size: 14, design: .monospaced))
                        .padding(.horizontal, 10).frame(height: 32)
                        .background(Color(p.side), in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(value == nil ? Color.red : Color(p.line)))
                        .accessibilityLabel("六位 HEX 色值").help("输入六位十六进制色值，例如 #8CCBE5")
                        .onSubmit { if let value { finish(value) } }
                        Text(value == nil ? "无效" : "HEX").font(model.ui(11, .medium, grow: false))
                            .foregroundStyle(Color(p.dim)).frame(width: 36)
                    }
                }
                VStack(spacing: 12) {
                    preview(false)
                    preview(true)
                }
                .frame(width: 174)
            }
        }
    }

    private var colorField: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                Color(hue: sample.hue, saturation: 1, brightness: 1)
                LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(model.palette.ink).opacity(0.15)))
            .overlay {
                handle(Color(sample.rgb)).position(x: sample.saturation * size.width, y: (1 - sample.brightness) * size.height)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                sample.saturation = min(1, max(0, event.location.x / size.width))
                sample.brightness = min(1, max(0, 1 - event.location.y / size.height))
                code = sample.hex
            })
        }
        .accessibilityRepresentation {
            Slider(value: component(\.saturation), in: 0...1) { Text("饱和度") }
            Slider(value: component(\.brightness), in: 0...1) { Text("明度") }
        }
    }

    private var hueBar: some View {
        GeometryReader { proxy in
            let size = proxy.size
            Capsule().fill(LinearGradient(colors: spectrum, startPoint: .leading, endPoint: .trailing))
                .overlay {
                    handle(Color(hue: sample.hue, saturation: 1, brightness: 1))
                        .position(x: sample.hue * size.width, y: size.height / 2)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                    sample.hue = min(1, max(0, event.location.x / size.width))
                    code = sample.hex
                })
        }
        .accessibilityRepresentation { Slider(value: component(\.hue), in: 0...1) { Text("色相") } }
    }

    private func component(_ key: WritableKeyPath<ColorSample, CGFloat>) -> Binding<CGFloat> {
        Binding(get: { sample[keyPath: key] }, set: {
            sample[keyPath: key] = $0
            code = sample.hex
        })
    }

    private func handle(_ fill: Color) -> some View {
        Circle().fill(fill).overlay(Circle().strokeBorder(.white, lineWidth: 2))
            .overlay(Circle().stroke(.black.opacity(0.4), lineWidth: 0.8))
            .frame(width: 16, height: 16).shadow(color: .black.opacity(0.15), radius: 1.5)
    }

    private func preview(_ dark: Bool) -> some View {
        let p = theme.palette(dark, color: sample.rgb)
        let shape = RoundedRectangle(cornerRadius: 10)
        return VStack(spacing: 0) {
            HStack(spacing: 4) {
                Image(systemName: dark ? "moon.fill" : "sun.max.fill")
                Text(dark ? "深色" : "浅色")
                Spacer()
                Text(theme.name).foregroundStyle(Color(p.ink))
            }
            .font(model.ui(11.5, .medium, grow: false)).foregroundStyle(Color(p.dim))
            .padding(.horizontal, 10).frame(height: 26).background(Color(p.side))
            if theme != .plain {
                SceneView(theme: theme, dark: dark, stage: 3, moving: false)
                    .frame(width: 290, height: 104).scaleEffect(0.6).frame(width: 174, height: 62)
                    .clipped().background(Color(p.side))
            } else {
                Text("随手记").font(model.ui(14, .semibold, grow: false))
                    .foregroundStyle(Color(p.ink)).frame(maxWidth: .infinity).frame(height: 62)
                    .background(Color(p.side))
            }
            HStack(spacing: 6) {
                Image(systemName: "doc.text").foregroundStyle(Color(p.accent))
                Text("阳台花园").foregroundStyle(Color(p.ink))
                Spacer()
                Text("今天").foregroundStyle(Color(p.dim))
            }
            .font(model.ui(12, grow: false)).padding(.horizontal, 10).frame(height: 28).background(Color(p.page))
        }
        .clipShape(shape).overlay(shape.strokeBorder(Color(p.line)))
        .accessibilityElement(children: .ignore).accessibilityLabel(dark ? "深色预览" : "浅色预览")
    }
}

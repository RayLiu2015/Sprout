import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    private var engineNote: String {
        switch model.prefs.engine {
        case .local:
            return localModelReady() ? "系统模型在本机生成标题，草稿内容留在这台 Mac 上。" : "系统模型暂不可用，先从正文提取标题。"
        case .claude:
            return claudePath == nil ? "未找到 claude 命令，先从正文提取标题。" : "通过本机 claude 命令将正文节选发送给 Claude。私人草稿和检测到疑似密钥的草稿不会发送。"
        case .rules:
            return "从正文提取标题，无需使用模型。"
        }
    }

    var body: some View {
        let p = model.palette
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text("主题与设置").font(model.ui(16, .semibold, grow: false))
                Spacer()
                Options(selection: $model.prefs.look, choices: Look.allCases, label: \.label)
                    .frame(width: 230).accessibilityLabel("外观")
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                ForEach(Theme.allCases) { ThemeCard(theme: $0) }
            }
            Color(p.line).frame(height: 1)
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 13) {
                GridRow {
                    Text("字体")
                    Options(selection: $model.prefs.face, choices: Face.allCases, label: \.label)
                        .accessibilityLabel("字体")
                }
                GridRow {
                    Text("字号")
                    HStack(spacing: 9) {
                        Slider(value: Binding(get: { model.prefs.fontSize }, set: { model.prefs.fontSize = $0.rounded() }), in: 10...48) { Text("正文字号") }
                            .labelsHidden()
                        Text("\(Int(model.prefs.fontSize)) pt").monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                        Button { model.zoom(0) } label: {
                            Image(systemName: "arrow.counterclockwise").frame(width: 22, height: 22)
                        }
                        .buttonStyle(.plain).foregroundStyle(Color(p.dim))
                        .help("恢复 17 pt（⌘0）").accessibilityLabel("恢复默认字号")
                    }
                }
                GridRow {
                    Text("显示")
                    HStack(spacing: 18) {
                        Toggle("自动换行", isOn: $model.prefs.wrap)
                        Toggle("行号", isOn: $model.prefs.numbers)
                        Toggle("动画", isOn: $model.prefs.motion)
                            .disabled(model.prefs.theme == .plain)
                    }.toggleStyle(.checkbox)
                }
            }
            Color(p.line).frame(height: 1)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 14) {
                    Text("自动标题")
                    Options(selection: $model.prefs.engine, choices: TitleEngine.allCases, label: \.label)
                        .accessibilityLabel("自动标题")
                }
                Text(engineNote).font(model.ui(11.5, grow: false)).foregroundStyle(Color(p.dim))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(model.ui(13, grow: false)).padding(20).frame(width: 440)
        .foregroundStyle(Color(p.ink)).tint(Color(p.accent))
        .background(Color(p.page).ignoresSafeArea())
    }
}

private struct Options<Value: Hashable>: View {
    @EnvironmentObject var model: AppModel
    @Binding var selection: Value
    let choices: [Value]
    let label: KeyPath<Value, String>
    var body: some View {
        let p = model.palette
        HStack(spacing: 2) {
            ForEach(choices, id: \.self) { choice in
                let active = selection == choice
                Button { selection = choice } label: {
                    Text(choice[keyPath: label]).lineLimit(1)
                        .font(model.ui(12.5, active ? .semibold : .regular, grow: false))
                        .foregroundStyle(Color(active ? p.page : p.ink))
                        .frame(maxWidth: .infinity).frame(height: 25)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color(p.accent).opacity(active ? 1 : 0)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(active ? [.isSelected] : [])
            }
        }
        .padding(3).background(RoundedRectangle(cornerRadius: 9).fill(Color(p.side)))
        .accessibilityElement(children: .contain)
    }
}

private struct ThemeCard: View {
    @EnvironmentObject var model: AppModel
    let theme: Theme
    var body: some View {
        let p = theme.palette(model.dark), on = model.prefs.theme == theme
        Button { model.prefs.theme = theme } label: {
            VStack(spacing: 6) {
                ZStack {
                    Color(p.side)
                    if theme == .plain {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach([54, 76, 36], id: \.self) { width in
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Color(width == 54 ? p.accent : p.dim).opacity(0.66))
                                    .frame(width: CGFloat(width), height: 3)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color(p.page))).padding(9)
                    } else {
                        SceneView(theme: theme, dark: model.dark, stage: 3, moving: false)
                            .frame(width: 208, height: 104).scaleEffect(0.61).frame(width: 124, height: 63)
                    }
                }
                .frame(height: 63).clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Color(on ? p.accent : p.dim).opacity(on ? 1 : 0.18), lineWidth: on ? 2 : 1)
                }
                Text(theme.name).font(model.ui(12, on ? .semibold : .regular, grow: false))
                    .foregroundStyle(Color(on ? model.palette.accent : model.palette.ink))
                    .overlay(alignment: .trailing) {
                        if on {
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 11))
                                .foregroundStyle(Color(p.accent)).offset(x: 16)
                        }
                    }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(theme.name)主题").accessibilityAddTraits(on ? .isSelected : [])
    }
}

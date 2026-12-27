import SwiftUI

struct RootView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let p = model.palette
        HStack(spacing: 0) {
            if model.prefs.sidebar {
                Sidebar().frame(width: model.prefs.sidebarWidth).background(Color(p.side))
                    .overlay(alignment: .trailing) { ResizeHandle() }
                    .transition(.move(edge: .leading))
            }
            VStack(spacing: 0) {
                Header()
                EditorHost(id: model.selection)
                Footer()
            }
            .background(Color(p.page))
        }
        .foregroundStyle(Color(p.ink))
        .tint(Color(p.accent))
        .overlay(alignment: .bottom) { ToastView().padding(.bottom, 44).padding(.leading, model.prefs.sidebar ? model.prefs.sidebarWidth : 0) }
        .ignoresSafeArea()
        .frame(minWidth: 620, minHeight: 400)
    }
}

struct EditorHost: NSViewRepresentable {
    @EnvironmentObject var model: AppModel
    let id: UUID?
    func makeNSView(context: Context) -> NSView { let v = NSView(); v.clipsToBounds = true; return v }
    func updateNSView(_ view: NSView, context: Context) {
        guard let id else { view.subviews.forEach { $0.removeFromSuperview() }; return }
        let scroll = model.pane(for: id).scroll
        guard scroll.superview !== view else { return }
        view.subviews.forEach { $0.removeFromSuperview() }
        scroll.frame = view.bounds
        scroll.autoresizingMask = [.width, .height]
        view.addSubview(scroll)
        model.pane(for: id).text.scheduleHighlight()
    }
}

/// 界面铺到了窗口顶部，盖住系统标题栏，这里标出哪些空白处当标题栏用。按住拖动窗口，双击由 SproutWindow 处理
struct TitlebarArea: NSViewRepresentable {
    final class Area: NSView {
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { if event.clickCount == 1 { window?.performDrag(with: event) } }
    }
    func makeNSView(context: Context) -> Area { Area() }
    func updateNSView(_ view: Area, context: Context) {}
}

/// 图标按钮：悬停才显底色，热区固定 28 点
struct IconButton: View {
    @EnvironmentObject var model: AppModel
    let symbol: String, help: String
    var on = false
    let run: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: run) {
            Image(systemName: symbol).font(model.icon(14, .medium))
                .foregroundStyle(Color(on ? model.palette.accent : model.palette.dim))
                .frame(width: 28 * min(model.scale, 1.3), height: 28 * min(model.scale, 1.3))
                .background(RoundedRectangle(cornerRadius: 7).fill(Color(model.palette.row).opacity(hover ? 1 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(help).accessibilityLabel(help).onHover { hover = $0 }
    }
}

struct ResizeHandle: View {
    @EnvironmentObject var model: AppModel
    @State private var start: Double?
    var body: some View {
        Rectangle().fill(Color(model.palette.line)).frame(width: 1)
            .overlay(Color.clear.frame(width: 9).contentShape(Rectangle())
                .onHover { $0 ? NSCursor.resizeLeftRight.push() : NSCursor.pop() }
                .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { drag in
                        if start == nil { start = model.prefs.sidebarWidth }
                        model.prefs.sidebarWidth = min(420, max(210, start! + drag.translation.width))
                    }
                    .onEnded { _ in start = nil }))
    }
}

// MARK: - 侧栏

struct Sidebar: View {
    @EnvironmentObject var model: AppModel
    @FocusState private var searching: Bool
    var body: some View {
        let p = model.palette
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                Spacer()
                IconButton(symbol: "sidebar.left", help: "收起侧边栏（⌃⌘S）") { withAnimation(.easeOut(duration: 0.18)) { model.prefs.sidebar = false } }
                IconButton(symbol: "square.and.pencil", help: "新建草稿（⌘N）") { model.create(shared: true) }
            }
            .padding(.horizontal, 10).frame(height: 46).background(TitlebarArea())
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(model.icon(12, .medium)).foregroundStyle(Color(p.dim))
                TextField("", text: $model.query, prompt: Text("搜标题和正文").foregroundStyle(Color(p.dim)))
                    .textFieldStyle(.plain).font(model.ui(13)).focused($searching)
                    .onSubmit { if let first = model.ordered.first { model.select(model.selection.flatMap { model.ordered.contains($0) ? $0 : nil } ?? first) } }
                    .onKeyPress(.downArrow) { model.stepQuietly(1); return .handled }
                    .onKeyPress(.upArrow) { model.stepQuietly(-1); return .handled }
                    .onExitCommand { model.query = ""; model.focusEditor() }
                if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill").font(model.icon(12)).foregroundStyle(Color(p.dim)) }
                        .buttonStyle(.plain).help("清空搜索")
                }
            }
            .padding(.horizontal, 9).frame(height: 30 * model.scale)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(p.page).opacity(model.dark ? 0.9 : 0.75)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(searching ? p.accent : p.line), lineWidth: searching ? 1.5 : 1))
            .padding(.horizontal, 12).padding(.bottom, 8)
            .onChange(of: model.searchFocus) { searching = true }
            SidebarList()
            SceneFooter()
        }
    }
}

struct SidebarList: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let p = model.palette, groups = model.groups
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    if groups.isEmpty {
                        Text(model.found != nil ? "没有找到「\(model.query.trimmed)」" : model.shelf == .archive ? "归档还是空的。⌘W 可以把写完的草稿收进来。" : "还没有草稿")
                            .font(model.ui(12)).foregroundStyle(Color(p.dim)).padding(16)
                    }
                    ForEach(groups) { group in
                        Text(group.id).font(model.ui(11, .semibold)).foregroundStyle(Color(p.dim))
                            .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 3)
                        ForEach(group.drafts) { DraftRow(draft: $0).id($0.id) }
                    }
                }
                .padding(.horizontal, 8).padding(.bottom, 12)
            }
            .scrollIndicators(.automatic)
            .onChange(of: model.selection) { _, id in if let id { proxy.scrollTo(id) } }
        }
    }
}

struct DraftRow: View {
    @EnvironmentObject var model: AppModel
    let draft: Draft
    @State private var hover = false
    var body: some View {
        let p = model.palette, chosen = model.selection == draft.id
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text(draft.title).font(model.ui(13, .medium)).lineLimit(1).contentTransition(.opacity)
                    .opacity(model.titling.contains(draft.id) ? 0.55 : 1)
                Spacer(minLength: 4)
                if hover {
                    Button { model.archive(draft.id) } label: {
                        Image(systemName: draft.archived ? "tray.and.arrow.up" : "archivebox").font(model.icon(11.5)).frame(width: 20 * model.scale, height: 16 * model.scale).contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(Color(p.dim)).help(draft.archived ? "放回草稿" : "归档")
                } else if !draft.shared {
                    Image(systemName: "lock.fill").font(model.icon(9.5)).foregroundStyle(Color(p.dim)).help("私人，AI 读不到")
                }
            }
            HStack(spacing: 6) {
                Text(when).monospacedDigit().foregroundStyle(Color(p.dim)).layoutPriority(1)
                Text(model.snippet(draft)).foregroundStyle(Color(p.dim)).lineLimit(1)
            }.font(model.ui(11.5))
        }
        .padding(.horizontal, 10).padding(.vertical, 7 * model.scale)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(p.row).opacity(chosen ? 1 : hover ? 0.45 : 0)))
        .contentShape(Rectangle())
        .onTapGesture { model.select(draft.id) }
        .onHover { hover = $0 }
        .contextMenu {
            Button(draft.pinned ? "取消置顶" : "置顶") { model.togglePin(draft.id) }
            Button("重命名") { model.select(draft.id, focus: false); model.renameFocus += 1 }
            Button("重新起标题") { model.considerTitle(draft.id, force: true) }
            Divider()
            Button("复制给 AI 的引用") { model.copyReference(draft.id) }
            Button(draft.shared ? "改为私人" : "改为 AI 可读") { model.toggleShare(draft.id) }
            Divider()
            Button(draft.archived ? "放回草稿" : "归档") { model.archive(draft.id) }
            Button("移到废纸篓", role: .destructive) { model.trash(draft.id) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.select(draft.id) }
    }
    private var when: String {
        guard let time = draft.edited else { return draft.kind.label }
        let f = DateFormatter()
        f.timeZone = beijing
        let same = dayKey(time) >= dayKey(Date().addingTimeInterval(-86400))      // 今天和昨天有分组名，只写钟点
        f.dateFormat = same ? "HH:mm" : dayKey(time).prefix(4) == dayKey(Date()).prefix(4) ? "M月d日" : "yyyy/M/d"
        return f.string(from: time)
    }
}

struct SceneFooter: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let p = model.palette, theme = model.prefs.theme, stage = Theme.stage(model.written)
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button { model.shelf = model.shelf == .desk ? .archive : .desk } label: {
                    Label(model.shelf == .desk ? "归档" : "回到草稿", systemImage: model.shelf == .desk ? "archivebox" : "chevron.left").font(model.ui(12, .medium))
                        .padding(.vertical, 5).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(Color(p.dim))
                Spacer()
                Text(theme == .plain ? "今天写了 \(model.written) 字" : theme.mood(stage)).font(model.ui(12)).foregroundStyle(Color(p.dim))
                    .help("今天写了 \(model.written) 字。大段粘贴不计入，每天零点重新开始")
            }
            .lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 14).frame(height: 32 * model.scale)
            if theme != .plain {
                SceneView(theme: theme, dark: model.dark, stage: stage, moving: model.prefs.motion && model.active && model.lively && !still, party: model.party)
                    .frame(height: 104)
            }
        }
    }
}

// MARK: - 主区

struct Header: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let p = model.palette
        HStack(spacing: 6) {
            if !model.prefs.sidebar {
                IconButton(symbol: "sidebar.left", help: "展开侧边栏（⌃⌘S）") { withAnimation(.easeOut(duration: 0.18)) { model.prefs.sidebar = true } }
                IconButton(symbol: "square.and.pencil", help: "新建草稿（⌘N）") { model.create(shared: true) }
            }
            if let d = model.current {
                TitleField(draft: d).id(d.id)
                Spacer(minLength: 8)
                Button { model.toggleShare(d.id) } label: {
                    Label(d.shared ? "AI 可读" : "私人", systemImage: d.shared ? "sparkles" : "lock.fill").font(model.ui(12, .medium))
                        .padding(.horizontal, 10).frame(height: 26 * model.scale)
                        .foregroundStyle(Color(d.shared ? p.accent : p.dim))
                        .background(Capsule().fill(Color(d.shared ? p.accent : p.dim).opacity(0.13)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain).help(d.shared ? "本机工具可以通过 sprout 命令读取。点一下改为私人" : "AI 读不到这篇。点一下改为 AI 可读")
                IconButton(symbol: "quote.bubble", help: "复制给 AI 的引用（⇧⌘C）") { model.copyReference(d.id) }
            } else { Spacer() }
            IconButton(symbol: "paintpalette", help: "主题与设置（⌘,）", on: model.showSettings) { model.showSettings.toggle() }
                .popover(isPresented: $model.showSettings, arrowEdge: .bottom) { SettingsView().environmentObject(model) }
        }
        .padding(.leading, model.prefs.sidebar ? 18 : 84).padding(.trailing, 12).frame(height: 46).background(TitlebarArea())
    }
}

struct TitleField: View {
    @EnvironmentObject var model: AppModel
    let draft: Draft
    @State private var text = ""
    @FocusState private var editing: Bool
    var body: some View {
        // 平时只占文字的宽度，右边空白留给拖动和双击；编辑时再铺开
        Text(text.isEmpty ? "标题" : text).lineLimit(1).hidden().padding(.trailing, 8)
            .frame(maxWidth: editing ? .infinity : nil, alignment: .leading)
            .overlay { TextField("", text: $text, prompt: Text("标题")).textFieldStyle(.plain).focused($editing) }
            .font(model.ui(14, .semibold))
            .help("点一下可以改标题。清空后恢复自动标题")
            .onAppear { text = draft.title }
            .onChange(of: draft.title) { _, new in if !editing { text = new } }
            .onChange(of: editing) { _, now in if !now { finish() } }
            .onChange(of: model.renameFocus) { editing = true }
            .onSubmit { finish(); model.focusEditor() }
            .onExitCommand { text = draft.title; model.focusEditor() }
    }
    private func finish() {
        if text != draft.title { model.rename(draft.id, text) }
        text = model.current?.id == draft.id ? model.current!.title : text
    }
}

struct Footer: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        HStack(spacing: 14) {
            if let d = model.current {
                Text("\(d.chars) 字")
                Text("\(d.lines) 行")
                if d.kind != .text { Text(d.kind.label) }
                if d.kind == .json, d.lines < 3 { Button("格式化") { model.formatJSON() }.buttonStyle(.plain).foregroundStyle(Color(model.palette.accent)) }
                Spacer()
                if d.archived { Text("已归档") }
                // 平时文字固定不变。跟着每次停顿来回换「正在保存」会在眼角一直闪
                Text(model.failing ? "还没存上，正在重试" : d.chars == 0 ? "自动保存，不用按 ⌘S" : "自动保存")
            }
        }
        .font(model.ui(11.5)).monospacedDigit().foregroundStyle(Color(model.palette.dim))
        .lineLimit(1).padding(.horizontal, 18).frame(height: 28 * model.scale)
    }
}

struct ToastView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        if let toast = model.toast {
            HStack(spacing: 14) {
                Text(toast.text).lineLimit(2)
                if let action = toast.action { Button(action) { model.runToast() }.buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(Color(model.dark ? model.palette.accent : model.palette.row)) }
            }
            .font(model.ui(12.5)).foregroundStyle(Color(model.dark ? model.palette.ink : model.palette.page))
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(model.dark ? model.palette.row : model.palette.ink)))
            .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
            .frame(maxWidth: 460)
            .transition(.opacity.combined(with: .offset(y: 8)))
            .id(toast.id)
        }
    }
}

// MARK: - 设置

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    private var engineNote: String {
        switch model.prefs.engine {
        case .local: return localModelReady() ? "用系统自带的端侧模型总结，内容不离开这台 Mac。" : "系统的端侧模型还没准备好，先按规则从正文提取标题。准备好后会自动用上。"
        case .claude: return claudePath == nil ? "没找到 claude 命令，先按规则起标题。" : "「AI 可读」草稿的节选会经本机 claude 命令发给 Claude。私人的和疑似含密钥的不发。"
        case .rules: return "按规则从正文提取，不用模型。"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(Theme.allCases) { ThemeCard(theme: $0) }
            }
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 12) {
                GridRow {
                    Text("明暗").gridColumnAlignment(.trailing)
                    Picker("", selection: $model.prefs.look) { ForEach(Look.allCases, id: \.self) { Text($0.label) } }.pickerStyle(.segmented).labelsHidden()
                }
                GridRow {
                    Text("字体")
                    Picker("", selection: $model.prefs.face) { ForEach(Face.allCases, id: \.self) { Text($0.label) } }.pickerStyle(.segmented).labelsHidden()
                }
                GridRow {
                    Text("字号")
                    HStack {
                        Slider(value: Binding(get: { model.prefs.fontSize }, set: { model.prefs.fontSize = $0.rounded() }), in: 10...48).labelsHidden()
                        Text("\(Int(model.prefs.fontSize))").monospacedDigit().frame(width: 24, alignment: .trailing)
                    }
                }
                GridRow {
                    Text("起标题")
                    VStack(alignment: .leading, spacing: 6) {
                        Picker("", selection: $model.prefs.engine) { ForEach(TitleEngine.allCases, id: \.self) { Text($0.label) } }.pickerStyle(.segmented).labelsHidden()
                        Text(engineNote).font(model.ui(11.5, grow: false)).foregroundStyle(Color(model.palette.dim)).fixedSize(horizontal: false, vertical: true)
                    }
                }
                GridRow {
                    Text("显示")
                    HStack(spacing: 16) {
                        Toggle("自动换行", isOn: $model.prefs.wrap); Toggle("行号", isOn: $model.prefs.numbers); Toggle("动画", isOn: $model.prefs.motion)
                    }.toggleStyle(.checkbox)
                }
            }
            .font(model.ui(13, grow: false))
        }
        .padding(18).frame(width: 430)
        .foregroundStyle(Color(model.palette.ink))
        .tint(Color(model.palette.accent))
        .background(Color(model.palette.page).padding(-40))      // 不用毛玻璃，任何主题下都看得清
    }
}

struct ThemeCard: View {
    @EnvironmentObject var model: AppModel
    let theme: Theme
    var body: some View {
        let p = theme.palette(model.dark), on = model.prefs.theme == theme
        Button { model.prefs.theme = theme } label: {
            VStack(spacing: 5) {
                ZStack {
                    Color(p.side)
                    if theme == .plain {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach([52, 70, 38], id: \.self) { RoundedRectangle(cornerRadius: 2).fill(Color(p.dim).opacity(0.5)).frame(width: $0, height: 4) }
                        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(p.page)).padding(10)
                    } else {
                        SceneView(theme: theme, dark: model.dark, stage: 3, moving: false).frame(width: 200, height: 104).scaleEffect(0.62).frame(width: 124, height: 64)
                    }
                }
                .frame(height: 64).clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(on ? Color(p.accent) : Color.primary.opacity(0.12), lineWidth: on ? 2.5 : 1))
                Text(theme.name).font(model.ui(12, on ? .semibold : .regular, grow: false))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(theme.name)主题").accessibilityAddTraits(on ? .isSelected : [])
    }
}

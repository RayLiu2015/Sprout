import SwiftUI

private extension Kind {
    var symbol: String {
        switch self {
        case .text: return "doc.text"
        case .json: return "curlybraces"
        case .link: return "link"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .log: return "text.alignleft"
        }
    }
}

struct Header: View {
    @EnvironmentObject var model: AppModel
    let compact: Bool

    var body: some View {
        let p = model.palette
        HStack(spacing: compact ? 3 : 6) {
            if !model.prefs.sidebar {
                IconButton(symbol: "sidebar.left", help: "展开侧边栏（⌃⌘S）") {
                    withAnimation(.easeOut(duration: 0.18)) { model.prefs.sidebar = true }
                }
                IconButton(symbol: "square.and.pencil", help: "新建草稿（⌘N）", primary: true) { model.create(shared: true) }
                Divider().frame(height: 18).padding(.horizontal, 5)
            }
            if let draft = model.current {
                TitleField(draft: draft, compact: compact).id(draft.id)
                Spacer(minLength: 4)
                Button { model.toggleShare(draft.id) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: draft.shared ? "sparkles" : "lock.fill")
                        if !compact { Text(draft.shared ? "AI 可读" : "私人") }
                    }
                    .font(model.ui(12, .medium)).fixedSize()
                    .padding(.horizontal, compact ? 8 : 10).frame(height: min(34, 28 * model.scale))
                    .foregroundStyle(Color(draft.shared ? p.accent : p.dim))
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color(draft.shared ? p.accent : p.dim).opacity(0.105)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(draft.shared ? "AI 可读，点击改为私人" : "私人，点击允许 AI 读取")
                .help(draft.shared ? "允许本机命令行读取。点击改为私人并清除历史快照" : "私人草稿。点击允许本机命令行读取")
                if !compact && draft.shared {
                    IconButton(symbol: "quote.bubble", help: "复制给 AI 的引用（⇧⌘C）") { model.copyReference(draft.id) }
                        .disabled(!model.canReference(draft))
                }
                Menu { DraftActions(draft: draft) } label: {
                    Image(systemName: "ellipsis.circle").font(model.icon(15, .medium))
                        .foregroundStyle(Color(p.dim)).frame(width: min(34, 29 * model.scale), height: 30)
                        .contentShape(Rectangle())
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .help("草稿操作").accessibilityLabel("草稿操作")
            } else { Spacer() }
            if !compact { Divider().frame(height: 18).padding(.horizontal, 2) }
            IconButton(symbol: "paintpalette", help: "主题与设置（⌘,）", on: model.showSettings) { model.showSettings.toggle() }
                .popover(isPresented: $model.showSettings, arrowEdge: .bottom) { SettingsView().environmentObject(model) }
        }
        .padding(.leading, model.prefs.sidebar ? 18 : 84).padding(.trailing, 12)
        .frame(height: model.toolbarHeight).background(TitlebarArea())
        .overlay(alignment: .bottom) { Color(p.line).frame(height: 1).opacity(0.75) }
    }
}

struct TitleField: View {
    @EnvironmentObject var model: AppModel
    let draft: Draft
    let compact: Bool
    @State private var text = ""
    @State private var editing = false
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 9) {
            if !compact {
                Image(systemName: draft.archived ? "archivebox" : draft.kind.symbol)
                    .font(model.icon(15, .medium)).foregroundStyle(Color(model.palette.accent))
                    .accessibilityHidden(true)
            }
            if editing {
                TextField("草稿标题", text: $text).textFieldStyle(.plain).focused($focused)
                    .onAppear { focused = true }
                    .onChange(of: focused) { _, now in if !now { finish() } }
                    .onSubmit { finish(); model.focusEditor() }
                    .onExitCommand { editing = false; model.focusEditor() }
            } else {
                Text(draft.title).lineLimit(1).truncationMode(.tail)
                    .accessibilityAddTraits(.isButton).accessibilityAction { begin() }
            }
        }
        .font(model.ui(14, .semibold))
        .padding(.vertical, 5).contentShape(Rectangle())
        .onTapGesture { if !editing { begin() } }
        .help("\(draft.title)\n点击改名，清空后恢复自动标题")
        .onChange(of: model.renameFocus) { begin() }
        .onDisappear { finish() }
    }
    private func begin() { text = draft.title; editing = true }
    private func finish() {
        guard editing else { return }
        editing = false
        if text != draft.title { model.rename(draft.id, text) }
    }
}

struct Footer: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let p = model.palette
        HStack(spacing: 12) {
            if let d = model.current {
                Text("\(d.chars) 字").fixedSize()
                Text("\(d.lines) 行").fixedSize()
                if d.kind == .json && d.lines < 3 {
                    Button("格式化") { model.formatJSON() }.buttonStyle(.plain)
                        .foregroundStyle(Color(p.accent))
                }
                Spacer(minLength: 0)
                if model.failing {
                    Label("保存失败，正在重试", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Color(p.mark)).layoutPriority(1)
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 15) {
                            if d.archived { Text("已归档") }
                            if let pane = model.pane { CursorReadout(position: pane.position) }
                            if d.kind != .text { Text(d.kind.label) }
                            Divider().frame(height: 12)
                            saveStatus
                        }.fixedSize()
                        saveStatus.fixedSize()
                        saveIcon
                    }
                }
            }
        }
        .font(model.ui(11.5)).monospacedDigit().foregroundStyle(Color(p.dim)).lineLimit(1)
        .padding(.horizontal, 18).frame(maxWidth: .infinity).frame(height: model.footerHeight)
        .overlay(alignment: .top) { Color(p.line).frame(height: 1).opacity(0.75) }
    }
    private var saveIcon: some View {
        Image(systemName: model.unsaved ? "clock" : "checkmark.circle")
            .foregroundStyle(Color(model.unsaved ? model.palette.dim : model.palette.accent))
            .accessibilityLabel(model.unsaved ? "等待自动保存" : "自动保存")
    }
    private var saveStatus: some View {
        HStack(spacing: 5) {
            saveIcon
            Text("自动保存").accessibilityHidden(true)
        }
    }
}

private struct CursorReadout: View {
    @ObservedObject var position: CursorPosition
    var body: some View {
        HStack(spacing: 8) {
            Text("行 \(position.line)")
            if let column = position.column { Text("列 \(column)") }
        }
    }
}

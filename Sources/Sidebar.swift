import SwiftUI

struct Sidebar: View {
    @EnvironmentObject var model: AppModel
    let compact: Bool
    let narrow: Bool
    @FocusState private var searching: Bool

    var body: some View {
        let p = model.palette
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                Spacer()
                IconButton(symbol: "sidebar.left", help: "收起侧边栏（⌃⌘S）") {
                    withAnimation(.easeOut(duration: 0.18)) { model.prefs.sidebar = false }
                }
                IconButton(symbol: "square.and.pencil", help: "新建草稿（⌘N）", primary: true) {
                    model.create(shared: true)
                }
            }
            .padding(.horizontal, 12).frame(height: model.toolbarHeight).background(TitlebarArea())
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").font(model.icon(12, .medium))
                    .foregroundStyle(Color(searching ? p.accent : p.dim)).accessibilityHidden(true)
                TextField("搜索草稿", text: $model.query, prompt: Text("搜索草稿").foregroundStyle(Color(p.dim)))
                    .textFieldStyle(.plain).font(model.ui(13)).focused($searching)
                    .onSubmit { model.submitSearch() }
                    .onKeyPress(.downArrow) { model.submitSearch(step: 1); return .handled }
                    .onKeyPress(.upArrow) { model.submitSearch(step: -1); return .handled }
                    .onExitCommand { model.clearSearch(); model.focusEditor() }
                    .accessibilityLabel("搜索所有草稿的标题和正文")
                if !model.query.isEmpty {
                    Button { model.clearSearch(); searching = true } label: {
                        Image(systemName: "xmark.circle.fill").font(model.icon(13)).foregroundStyle(Color(p.dim))
                    }
                    .buttonStyle(.plain).help("清空搜索").accessibilityLabel("清空搜索")
                } else if !searching && (!narrow || model.scale < 1.25) {
                    Text("⌘P").font(.system(size: 11.5, weight: .medium)).foregroundStyle(Color(p.dim))
                        .padding(.horizontal, 4).padding(.vertical, 1.5)
                        .background(RoundedRectangle(cornerRadius: 4).fill(Color(p.dim).opacity(0.10)))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10).frame(height: max(32, 30 * model.scale))
            .background(RoundedRectangle(cornerRadius: 9).fill(Color(p.page).opacity(0.87)))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color(searching ? p.accent : p.line), lineWidth: searching ? 1.5 : 1))
            .contentShape(Rectangle()).onTapGesture { searching = true }
            .padding(.horizontal, 12).padding(.bottom, 6)
            .onChange(of: model.searchFocus) { searching = true }
            SidebarList()
            SceneFooter(compact: compact)
        }
    }
}

struct SidebarList: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let p = model.palette, groups = model.groups
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if groups.isEmpty { emptyState }
                    ForEach(groups) { group in
                        HStack(spacing: 5) {
                            if group.id == "置顶" {
                                Image(systemName: "pin.fill").font(model.icon(10, .semibold))
                            }
                            Text(group.id)
                            Spacer()
                            Text("\(group.drafts.count)").monospacedDigit()
                        }
                        .font(model.ui(11, .semibold)).foregroundStyle(Color(p.dim))
                        .padding(.horizontal, 11).padding(.top, 12).padding(.bottom, 4)
                        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                        ForEach(group.drafts) { DraftRow(draft: $0).id($0.id) }
                    }
                }
                .padding(.horizontal, 8).padding(.bottom, 14)
            }
            .onChange(of: model.selection) { _, id in if let id { proxy.scrollTo(id) } }
        }
    }

    private var emptyState: some View {
        let search = model.found != nil, archive = model.shelf == .archive
        return VStack(spacing: 9) {
            Image(systemName: search ? "magnifyingglass" : archive ? "archivebox" : "doc.text")
                .font(.system(size: 23, weight: .light)).accessibilityHidden(true)
            Text(search ? "没有匹配的草稿" : archive ? "还没有归档" : "还没有草稿")
                .font(model.ui(13, .medium))
            if search {
                Button("清空搜索") { model.clearSearch(); model.searchFocus += 1 }
                    .buttonStyle(.plain).foregroundStyle(Color(model.palette.accent))
            } else if archive {
                Text("按 ⌘W 归档当前草稿")
            } else {
                Button("新建草稿") { model.create(shared: true) }
                    .buttonStyle(.plain).foregroundStyle(Color(model.palette.accent))
            }
        }
        .font(model.ui(12)).foregroundStyle(Color(model.palette.dim))
        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 32)
    }
}

struct DraftRow: View {
    @EnvironmentObject var model: AppModel
    let draft: Draft
    @State private var hover = false
    var body: some View {
        let p = model.palette, chosen = model.selection == draft.id
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(model.highlighted(draft.title)).font(model.ui(13.5, chosen ? .semibold : .medium))
                    .lineLimit(1).contentTransition(.opacity)
                Spacer(minLength: 0)
                if !draft.shared {
                    Image(systemName: "lock.fill").font(model.icon(10)).foregroundStyle(Color(p.dim))
                        .accessibilityLabel("私人").help("私人，命令行不可读")
                }
                if model.titling.contains(draft.id) {
                    Image(systemName: "sparkles").font(model.icon(11)).foregroundStyle(Color(p.accent))
                        .accessibilityLabel("正在生成标题")
                }
            }
            HStack(spacing: 6) {
                if let time = draft.edited {
                    Text(Self.dateLabel(time)).font(model.ui(11)).monospacedDigit().fixedSize()
                    Circle().fill(Color(p.dim).opacity(0.55)).frame(width: 2.5, height: 2.5)
                }
                Text(draft.chars == 0 ? AttributedString("尚未输入") : model.snippet(draft))
                    .font(model.ui(11.5)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color(p.dim)).lineLimit(1)
        }
        .padding(.leading, 12).padding(.trailing, 10).padding(.vertical, 9 * model.scale)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color(p.row).opacity(chosen ? 1 : hover ? 0.48 : 0)))
        .overlay(alignment: .leading) {
            if chosen {
                Capsule().fill(Color(p.accent)).frame(width: 3, height: 23 * model.scale)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { model.select(draft.id) }
        .overlay(alignment: .bottomTrailing) {
            if hover && model.canMove(draft.id) {
                Button { model.archive(draft.id) } label: {
                    Image(systemName: draft.archived ? "tray.and.arrow.up" : "archivebox")
                        .font(model.icon(12, .medium)).frame(width: 25, height: 22)
                        .foregroundStyle(Color(p.dim))
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color(chosen ? p.row : p.page)))
                        .contentShape(Rectangle())
                }
                .padding(.trailing, 5).padding(.bottom, 5)
                .buttonStyle(.plain).help(draft.archived ? "放回草稿" : "归档")
                .accessibilityLabel(draft.archived ? "放回草稿" : "归档")
            }
        }
        .onHover { hover = $0 }
        .contextMenu { DraftActions(draft: draft) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.select(draft.id) }
    }

    private static let formats: [DateFormatter] = ["HH:mm", "M月d日", "yyyy/M/d"].map { pattern in
        let format = dayFormatter()
        format.dateFormat = pattern
        return format
    }
    private static func dateLabel(_ time: Date) -> String {
        let day = dayKey(time)
        let index = day >= dayKey(Date().addingTimeInterval(-86400)) ? 0 : day.prefix(4) == dayKey(Date()).prefix(4) ? 1 : 2
        return formats[index].string(from: time)
    }
}

struct DraftActions: View {
    @EnvironmentObject var model: AppModel
    let draft: Draft
    var body: some View {
        Button(draft.pinned ? "取消置顶" : "置顶", systemImage: draft.pinned ? "pin.slash" : "pin") { model.togglePin(draft.id) }
        Button("重命名", systemImage: "pencil") {
            model.select(draft.id, focus: false)
            DispatchQueue.main.async { model.renameFocus += 1 }
        }
        Button("重新生成标题", systemImage: "text.badge.star") { model.considerTitle(draft.id, force: true) }
            .disabled(draft.chars == 0)
        Divider()
        Button("复制给 AI 的引用", systemImage: "quote.bubble") { model.copyReference(draft.id) }
            .disabled(!model.canReference(draft))
        Button(draft.shared ? "改为私人" : "允许 AI 读取", systemImage: draft.shared ? "lock" : "lock.open") { model.toggleShare(draft.id) }
        Divider()
        Button(draft.archived ? "放回草稿" : "归档", systemImage: draft.archived ? "tray.and.arrow.up" : "archivebox") { model.archive(draft.id) }
            .disabled(!model.canMove(draft.id))
        Button("移到废纸篓", systemImage: "trash", role: .destructive) { model.trash(draft.id) }
            .disabled(!model.canMove(draft.id))
    }
}

struct SceneFooter: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var still
    let compact: Bool
    var body: some View {
        let p = model.palette, theme = model.prefs.theme, stage = Theme.stage(model.written)
        let archive = model.shelf == .archive
        let scene = theme != .plain && !compact
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                Button { model.toggleShelf() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: archive ? "chevron.left" : "archivebox")
                        Text(archive ? "草稿" : "归档")
                    }
                    .font(model.ui(12, .medium)).padding(.vertical, 6).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(Color(archive ? p.accent : p.dim))
                Spacer(minLength: 0)
                ViewThatFits(in: .horizontal) {
                    Text(scene ? theme.mood(stage) : "今日 \(model.written) 字")
                    Text("\(model.written) 字")
                }
                .font(model.ui(11.5)).foregroundStyle(Color(p.dim))
                .help("今天写了 \(model.written) 字。每天零点重新开始")
            }
            .lineLimit(1).padding(.horizontal, 16).frame(height: model.footerHeight)
            if scene {
                SceneView(theme: theme, dark: model.dark, stage: stage, moving: model.prefs.motion && model.active && model.lively && !still, party: model.party)
                    .frame(height: 100)
            }
        }
        .background(Color(p.side))
        .overlay(alignment: .top) { Color(p.line).frame(height: 1) }
    }
}

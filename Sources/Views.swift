import SwiftUI

struct RootView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let p = model.palette
        GeometryReader { proxy in
            // 窄窗口临时压缩侧栏，不覆盖用户拖出的首选宽度。
            let limit = max(210, min(420, proxy.size.width - 390))
            let width = min(model.prefs.sidebarWidth, limit)
            HStack(spacing: 0) {
                if model.prefs.sidebar {
                    Sidebar(compact: proxy.size.height < 540, narrow: width < 246)
                        .frame(width: width)
                        .background(Color(p.side))
                        .overlay(alignment: .trailing) { ResizeHandle(width: width, limit: limit) }
                        .transition(.move(edge: .leading))
                }
                VStack(spacing: 0) {
                    Header(compact: proxy.size.width - (model.prefs.sidebar ? width : 0) < 500)
                    EditorHost(id: model.selection)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Footer()
                }
                .background(Color(p.page))
                .overlay(alignment: .bottom) {
                    ToastView().padding(.horizontal, 12).padding(.bottom, model.footerHeight + 10)
                }
            }
        }
        .foregroundStyle(Color(p.ink))
        .tint(Color(p.accent))
        .ignoresSafeArea()
        .frame(minWidth: 620, minHeight: 400)
    }
}

/// 复用草稿的滚动视图。切换草稿与窗口缩放同帧发生时，也要按新的可用区域排版。
struct EditorHost: NSViewRepresentable {
    @EnvironmentObject var model: AppModel
    let id: UUID?

    final class Host: NSView {
        override var isFlipped: Bool { true }
        override func layout() {
            super.layout()
            if let scroll = subviews.first, scroll.frame != bounds { scroll.frame = bounds }
        }
    }
    func makeNSView(context: Context) -> Host {
        let view = Host()
        view.clipsToBounds = true
        return view
    }
    func updateNSView(_ view: Host, context: Context) {
        guard let id else { view.subviews.forEach { $0.removeFromSuperview() }; return }
        let pane = model.pane(for: id)
        guard pane.scroll.superview !== view else { return }
        view.subviews.forEach { $0.removeFromSuperview() }
        pane.scroll.frame = view.bounds
        pane.scroll.autoresizingMask = [.width, .height]
        view.addSubview(pane.scroll)
        view.needsLayout = true
        pane.text.scheduleHighlight()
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

struct IconButton: View {
    @EnvironmentObject var model: AppModel
    let symbol: String, help: String
    var on = false
    var primary = false
    let run: () -> Void
    @State private var hover = false
    var body: some View {
        let p = model.palette
        let side = min(36, 30 * model.scale)
        Button(action: run) {
            Image(systemName: symbol).font(model.icon(14, .medium))
                .foregroundStyle(Color(primary || on || hover ? p.accent : p.dim))
                .frame(width: side, height: side)
                .background {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(p.accent).opacity(hover || on ? 0.17 : primary ? 0.105 : 0))
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(help).accessibilityLabel(help).onHover { hover = $0 }
    }
}

struct ResizeHandle: View {
    @EnvironmentObject var model: AppModel
    let width, limit: CGFloat
    @State private var start: Double?
    @State private var hover = false
    var body: some View {
        let active = hover || start != nil
        Rectangle().fill(Color(active ? model.palette.accent : model.palette.line))
            .frame(width: active ? 2 : 1)
            .overlay {
                Color.clear.frame(width: 9).contentShape(Rectangle())
                    .onHover { over in
                        guard hover != over else { return }
                        hover = over
                        if over { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                    }
                    .onDisappear { if hover { NSCursor.pop(); hover = false } }
                    .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                        .onChanged { drag in
                            let base = start ?? width
                            start = base
                            model.prefs.sidebarWidth = min(limit, max(210, base + drag.translation.width)).rounded()
                        }
                        .onEnded { _ in start = nil })
            }
            .accessibilityLabel("侧边栏宽度")
            .accessibilityAdjustableAction { direction in
                model.prefs.sidebarWidth = min(limit, max(210, width + (direction == .increment ? 10 : -10)))
            }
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

import AppKit
import SwiftUI
import UniformTypeIdentifiers

extension AppModel {
    func focusEditor() { if let text = pane?.text { text.window?.makeFirstResponder(text) } }
    func formatJSON() { if pane?.text.formatJSON() != true { say("这不是完整的 JSON，没有改动") } }
}

/// 系统在窗口层就截走标题栏区域的点击，视图收不到，所以双击在这里处理，并遵循系统设置里的双击行为
final class SproutWindow: NSWindow {
    private var swallowUp = false
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown {
            swallowUp = false
            if event.clickCount == 2, let root = contentView?.superview,
               root.hitTest(root.convert(event.locationInWindow, from: nil)) is TitlebarArea.Area {
                swallowUp = true       // 配对的抬起也不交给系统，免得放大后又被还原
                switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
                case "None": break
                case "Minimize": performMiniaturize(nil)
                default: performZoom(nil)
                }
                return
            }
        } else if event.type == .leftMouseUp, swallowUp { swallowUp = false; return }
        super.sendEvent(event)
    }
}

@MainActor final class SproutApp: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    let model: AppModel
    private(set) var window: NSWindow!
    private var watch: NSKeyValueObservation?
    private let interactive: Bool
    init(model: AppModel? = nil, interactive: Bool = true) {
        self.model = model ?? AppModel()
        self.interactive = interactive
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        do {
            let status = try model.open()
            showWindow()
            var notices = [String]()
            if status.recovered > 0 { notices.append("\(status.recovered) 篇草稿缺少有效信息，已按私人处理。") }
            if status.unreadable > 0 { notices.append("\(status.unreadable) 篇正文无法读取，已保留原文件。") }
            if !notices.isEmpty { model.say(notices.joined()) }
        } catch {
            NSAlert(error: error).runModal()
            NSApp.terminate(nil)
        }
        watch = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in DispatchQueue.main.async { self?.model.applyLook() } }
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.model.refreshDay() } }
    }
    func showWindow() {
        model.applyLook()
        window = SproutWindow(contentRect: NSRect(x: 0, y: 0, width: 1080, height: 720), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "芒种草稿"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(rootView: RootView().environmentObject(model))
        window.center()
        if interactive {
            window.setFrameAutosaveName("Sprout")
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else {
            // 渲染测试不能抢用户的键盘焦点，或改写应用的窗口位置。
            window.isRestorable = false
            window.ignoresMouseEvents = true
            window.animationBehavior = .none
            window.alphaValue = 0
            window.orderBack(nil)
        }
        placeLights()
        DispatchQueue.main.async { self.model.focusEditor() }
    }
    /// 红绿灯和顶栏居中对齐
    private func placeLights() {
        for (i, kind) in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].enumerated() {
            guard let button = window.standardWindowButton(kind), let bar = button.superview else { continue }
            button.setFrameOrigin(NSPoint(x: 16 + CGFloat(i) * 21, y: bar.bounds.height - model.toolbarHeight / 2 - button.frame.height / 2))
        }
    }
    func windowDidResize(_ notification: Notification) { placeLights() }
    func windowDidBecomeKey(_ notification: Notification) { model.active = true; placeLights() }
    func windowDidResignKey(_ notification: Notification) { placeLights() }
    func applicationDidResignActive(_ notification: Notification) { model.active = false; model.flush() }
    func applicationDidBecomeActive(_ notification: Notification) { model.active = true; model.refreshDay() }
    func windowWillClose(_ notification: Notification) { model.active = false; model.flush(force: true) }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { window.makeKeyAndOrderFront(nil); return true }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model.close() { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "还有内容没写进磁盘"
        alert.informativeText = "先别退出。检查磁盘空间后再试，或把正文复制到别处。"
        alert.addButton(withTitle: "回去看看")
        alert.addButton(withTitle: "放弃这些改动并退出")
        return alert.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
    }

    // MARK: 菜单
    private func buildMenu() {
        let bar = NSMenu()
        func menu(_ title: String, _ build: (NSMenu) -> Void) {
            let sub = NSMenu(title: title)
            bar.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = sub
            build(sub)
        }
        @discardableResult func add(_ m: NSMenu, _ title: String, _ action: Selector, _ key: String = "", _ flags: NSEvent.ModifierFlags = .command, mine: Bool = true, tag: Int = 0) -> NSMenuItem {
            let item = m.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = flags
            if mine { item.target = self }
            item.tag = tag
            return item
        }
        let up = String(UnicodeScalar(NSUpArrowFunctionKey)!), down = String(UnicodeScalar(NSDownArrowFunctionKey)!)
        menu("芒种草稿") { m in
            add(m, "关于芒种草稿", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), mine: false)
            m.addItem(.separator())
            add(m, "主题与设置…", #selector(settings), ",")
            m.addItem(.separator())
            add(m, "隐藏", #selector(NSApplication.hide(_:)), "h", mine: false)
            add(m, "退出芒种草稿", #selector(NSApplication.terminate(_:)), "q", mine: false)
        }
        menu("文件") { m in
            add(m, "新建草稿", #selector(newDraft), "n")
            add(m, "新建私人草稿", #selector(newPrivate), "n", [.command, .shift])
            add(m, "把文本文件读成草稿…", #selector(openFiles), "o")
            add(m, "从 Sublime 搬过来", #selector(sublime))
            m.addItem(.separator())
            add(m, "立即保存", #selector(save), "s")
            add(m, "导出为文件…", #selector(export), "s", [.command, .shift])
            m.addItem(.separator())
            add(m, "归档", #selector(archive), "w")
            add(m, "恢复最近归档的", #selector(reopen), "t", [.command, .shift])
            add(m, "移到废纸篓", #selector(trash), "\u{8}", [.command, .option])
            add(m, "关闭窗口", #selector(NSWindow.performClose(_:)), "w", [.command, .shift], mine: false)
        }
        menu("编辑") { m in
            add(m, "撤销", Selector(("undo:")), "z", mine: false); add(m, "重做", Selector(("redo:")), "z", [.command, .shift], mine: false)
            m.addItem(.separator())
            add(m, "剪切", #selector(NSText.cut(_:)), "x", mine: false); add(m, "复制", #selector(NSText.copy(_:)), "c", mine: false)
            add(m, "粘贴", #selector(NSText.paste(_:)), "v", mine: false); add(m, "全选", #selector(NSText.selectAll(_:)), "a", mine: false)
            m.addItem(.separator())
            let find = #selector(NSTextView.performFindPanelAction(_:))
            add(m, "查找…", find, "f", mine: false, tag: 1); add(m, "查找并替换…", find, "f", [.command, .option], mine: false, tag: 12)
            add(m, "下一个", find, "g", mine: false, tag: 2); add(m, "上一个", find, "g", [.command, .shift], mine: false, tag: 3)
            m.addItem(.separator())
            add(m, "复制当前行", #selector(DraftTextView.duplicateLine(_:)), "d", [.command, .shift], mine: false)
            add(m, "删除当前行", #selector(DraftTextView.deleteLine(_:)), "k", [.control, .shift], mine: false)
            add(m, "上移一行", #selector(DraftTextView.moveLineUp(_:)), up, [.command, .control], mine: false)
            add(m, "下移一行", #selector(DraftTextView.moveLineDown(_:)), down, [.command, .control], mine: false)
            add(m, "增加缩进", #selector(DraftTextView.indent(_:)), "]", mine: false); add(m, "减少缩进", #selector(DraftTextView.outdent(_:)), "[", mine: false)
            add(m, "格式化 JSON", #selector(json), "j", [.command, .control])
        }
        menu("草稿") { m in
            add(m, "搜索全部草稿", #selector(search), "f", [.command, .shift])
            add(m, "快速切换", #selector(search), "p")
            m.addItem(.separator())
            add(m, "上一篇", #selector(previous), up, [.command, .option]); add(m, "下一篇", #selector(next), down, [.command, .option])
            for n in 1...9 { let i = add(m, "第 \(n) 篇", #selector(jump(_:)), "\(n)", tag: n - 1); i.isHidden = true; i.allowsKeyEquivalentWhenHidden = true }
            m.addItem(.separator())
            add(m, "重命名", #selector(rename), "r"); add(m, "重新起标题", #selector(retitle)); add(m, "置顶", #selector(pin))
            m.addItem(.separator())
            add(m, "允许 AI 读取", #selector(share)); add(m, "复制给 AI 的引用", #selector(reference), "c", [.command, .shift])
        }
        menu("显示") { m in
            add(m, "侧边栏", #selector(sidebar), "s", [.command, .control])
            m.addItem(.separator())
            add(m, "放大文字", #selector(bigger), "+")
            let twin = add(m, "放大文字", #selector(bigger), "="); twin.isHidden = true; twin.allowsKeyEquivalentWhenHidden = true
            add(m, "缩小文字", #selector(smaller), "-"); add(m, "恢复默认字号", #selector(normal), "0")
            m.addItem(.separator())
            add(m, "自动换行", #selector(wrap), "z", [.option, .command]); add(m, "行号", #selector(numbers))
            add(m, "切换深浅色", #selector(flip), "l", [.command, .shift])
            let themes = NSMenu(title: "主题")
            for (i, t) in Theme.allCases.enumerated() { add(themes, t.name, #selector(theme(_:)), tag: i) }
            m.addItem(withTitle: "主题", action: nil, keyEquivalent: "").submenu = themes
            m.addItem(.separator())
            add(m, "进入全屏幕", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control], mine: false)
        }
        NSApp.mainMenu = bar
    }
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        let d = model.current
        switch item.action {
        case #selector(share): item.state = d?.shared == true ? .on : .off
        case #selector(reference): return d.map(model.canReference) ?? false
        case #selector(pin): item.state = d?.pinned == true ? .on : .off
        case #selector(archive), #selector(trash):
            if item.action == #selector(archive) { item.title = d?.archived == true ? "放回草稿" : "归档" }
            return d.map { model.canMove($0.id) } ?? false
        case #selector(sidebar): item.state = model.prefs.sidebar ? .on : .off
        case #selector(wrap): item.state = model.prefs.wrap ? .on : .off
        case #selector(numbers): item.state = model.prefs.numbers ? .on : .off
        case #selector(theme(_:)): item.state = Theme.allCases[item.tag] == model.prefs.theme ? .on : .off
        default: break
        }
        return true
    }
    private func current(_ run: (UUID) -> Void) { if let id = model.selection { run(id) } }
    @objc private func settings() { model.showSettings.toggle() }
    @objc private func newDraft() { window.makeKeyAndOrderFront(nil); model.create(shared: true) }
    @objc private func newPrivate() { window.makeKeyAndOrderFront(nil); model.create(shared: false) }
    @objc private func sublime() { model.importSublime() }
    @objc private func save() { if model.flush(force: true) { model.say("已保存。平时会自动保存，不用按 ⌘S") } }
    @objc private func archive() { current(model.archive) }
    @objc private func reopen() { model.reopenArchived() }
    @objc private func trash() { current(model.trash) }
    @objc private func json() { model.formatJSON() }
    @objc private func search() { model.prefs.sidebar = true; DispatchQueue.main.async { self.model.searchFocus += 1 } }
    @objc private func previous() { model.step(-1) }
    @objc private func next() { model.step(1) }
    @objc private func jump(_ item: NSMenuItem) { model.jump(item.tag) }
    @objc private func rename() { model.renameFocus += 1 }
    @objc private func retitle() { current { model.considerTitle($0, force: true) } }
    @objc private func pin() { current(model.togglePin) }
    @objc private func share() { current(model.toggleShare) }
    @objc private func reference() { current(model.copyReference) }
    @objc private func sidebar() { withAnimation(.easeOut(duration: 0.18)) { model.prefs.sidebar.toggle() } }
    @objc private func bigger() { model.zoom(1) }
    @objc private func smaller() { model.zoom(-1) }
    @objc private func normal() { model.zoom(0) }
    @objc private func wrap() { model.prefs.wrap.toggle() }
    @objc private func numbers() { model.prefs.numbers.toggle() }
    @objc private func flip() { model.prefs.look = model.dark ? .light : .dark }
    @objc private func theme(_ item: NSMenuItem) { model.prefs.theme = Theme.allCases[item.tag] }
    @objc private func openFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.message = "会复制一份内容当草稿，原文件不受影响"
        if panel.runModal() == .OK { model.importFiles(panel.urls) }
    }
    @objc private func export() {
        guard let d = model.current, let text = model.pane?.text.string else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.allowsOtherFileTypes = true
        panel.nameFieldStringValue = d.title.replacingOccurrences(of: "/", with: " ") + (d.kind == .json ? ".json" : ".txt")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try Data(text.utf8).write(to: url, options: .atomic); model.say("已导出到 \(url.lastPathComponent)") } catch { NSAlert(error: error).runModal() }
    }
}

import AppKit
import SwiftUI

// 用临时目录和虚构草稿跑真实窗口，检查编辑、保存、切换，并输出截图。
var failures = 0
func check(_ ok: Bool, _ name: String, line: Int = #line) { if !ok { failures += 1; print("✗ 第 \(line) 行 \(name)") } }
func spin(_ seconds: Double = 0.05) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
let shots = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? ".build/shots", isDirectory: true)

/// 用标准色域导出示例，避免附带当前显示器的设备配置。
@MainActor func capture(_ view: NSView, name: String) throws {
    guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw CocoaError(.fileWriteUnknown) }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    guard let standard = bitmap.converting(to: .sRGB, renderingIntent: .relativeColorimetric),
          let data = standard.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try data.write(to: shots.appendingPathComponent(name + ".png"))
}

let demo: [(String, String, TitleSource, Bool, Double)] = [
    ("阳台花园观察记录", "## 阳台花园观察记录\n\n每天观察一次，记录叶片数量。\n\n1. 检查盆土\n2. 给薄荷浇水\n3. 整理 https://example.org/garden 里的图表\n\n- [x] 标记第一株幼苗\n- [ ] 记录日照时间\n\n> 晴天再拍一张照片。\n", .ai, true, 60),
    ("周末植物集市", "准备几盆薄荷。\n给每一盆配一张手写的种植卡。", .ai, true, 3000),
    ("JSON · code、data、retry", #"{"code":0,"data":{"retry":3,"tags":["red","blue"]},"msg":"ok"}"#, .rule, true, 9000),
    ("春日读书会", "从一本绘本开始，轮流分享喜欢的插图。", .ai, true, 90000),
    ("蓝莓松饼", "准备面粉和蓝莓。", .user, false, 100000),
    ("代码 · drawLeaf", "- (void)drawLeaf {\n    [self draw];\n    return;\n}", .rule, true, 260000),
    ("纸飞机折法", "沿中线对折，再折出机翼。", .ai, true, 400000)
]

@MainActor func run() throws {
    try reviewTests()
    let home = FileManager.default.temporaryDirectory.appendingPathComponent("sprout-ui-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    try FileManager.default.createDirectory(at: shots, withIntermediateDirectories: true)
    let store = DraftStore(root: home)
    try store.prepare()
    var prefs = Prefs()
    prefs.engine = .rules; prefs.look = .light; prefs.motion = false
    try JSONEncoder().encode(prefs).write(to: home.appendingPathComponent("settings.json"))
    try JSONEncoder().encode([dayKey(Date()): 520]).write(to: home.appendingPathComponent("activity.json"))
    for (title, body, source, shared, ago) in demo {
        var d = Draft()
        d.shared = shared
        d.created = Date().addingTimeInterval(-ago)
        d.touch(body, at: d.created)
        d.title = title; d.titleSource = source; d.titledAt = d.chars
        try store.save(d, body: body)
    }
    let app = SproutApp(model: AppModel(store: store), interactive: false)
    NSApp.delegate = app
    app.applicationDidFinishLaunching(Notification(name: .init("test")))
    let model = app.model, window = app.window!
    window.setFrame(NSRect(x: 60, y: 60, width: 1080, height: 700), display: true)
    spin(0.4)
    func shot(_ name: String) throws {
        spin(0.25)
        try capture(window.contentView!.superview!, name: name)
    }
    func disk(_ id: UUID) -> String { store.text(id) ?? "" }

    // 双击顶栏空白处放大，再双击还原。真实走窗口的事件分发，能测出哪层视图把点击吃掉了
    func doubleClick(_ x: CGFloat, _ fromTop: CGFloat) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            window.sendEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: window.frame.height - fromTop), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 2, pressure: 1)!)
        }
        spin(0.5)
    }
    let small = window.frame
    for (name, x, y) in [("顶栏中间", 600.0, 23.0), ("顶栏上沿", 700, 6), ("顶栏下沿", 700, 42), ("侧栏顶部", 130, 23)] {
        doubleClick(x, y)
        check(window.frame.width > small.width + 100, "双击\(name)放大")
        window.setFrame(small, display: true); spin(0.1)
    }
    doubleClick(600, 23)
    check(window.frame.height > small.height + 50, "放大后高度也铺满")
    doubleClick(600, 23)
    check(abs(window.frame.width - small.width) < 2, "再次双击还原")
    window.setFrame(small, display: true); spin(0.1)

    doubleClick(300, 23); check(abs(window.frame.width - small.width) < 2, "双击标题文字是改名，不放大")
    window.makeFirstResponder(nil); spin(0.1)
    // 新建、输入、自动保存
    let first = model.selection!
    check(model.current?.title == "阳台花园观察记录", "打开最近的一篇")
    model.create(shared: true)
    let fresh = model.selection!
    check(!FileManager.default.fileExists(atPath: store.body(fresh).path), "空白稿不落盘")
    var text: DraftTextView { model.pane!.text }
    text.insertText("1. 第一步", replacementRange: NSRange(location: 0, length: 0))
    text.insertNewline(nil)
    check(text.string == "1. 第一步\n2. ", "编号自动续上")
    text.insertNewline(nil)
    check(text.string == "1. 第一步\n", "空项回车结束列表")
    text.insertText("收尾", replacementRange: text.selectedRange())
    spin(0.7)
    check(disk(fresh) == "1. 第一步\n收尾", "停笔后自动保存")
    check(model.current?.title == "第一步 · 收尾", "规则标题")
    check(model.written > 520, "累计当天字数")
    // 切走再回来：撤销记录还在
    model.select(first); spin()
    model.select(fresh); spin()
    text.undoManager?.undo()
    check(text.string != "1. 第一步\n收尾", "切换后仍可撤销")
    text.undoManager?.redo()
    // 行操作
    indentationTests(text, in: window)
    text.string = "a\nb\nc"; text.setSelectedRange(NSRange(location: 4, length: 0))
    text.moveLineUp(nil); check(text.string == "a\nc\nb", "末行上移 \(text.string.debugDescription)")
    text.moveLineDown(nil); check(text.string == "a\nb\nc", "下移 \(text.string.debugDescription)")
    text.duplicateLine(nil); check(text.string == "a\nb\nc\nc", "复制行 \(text.string.debugDescription)")
    text.deleteLine(nil); check(text.string == "a\nb\nc", "删除行 \(text.string.debugDescription)")
    text.selectAll(nil); text.insertTab(nil); check(text.string == "    a\n    b\n    c", "多行缩进")
    text.insertBacktab(nil); check(text.string == "a\nb\nc", "减少缩进")
    // JSON：不动数字原文和键顺序
    text.string = #"{"b":1.10,"a":[],"c":{"x":12345678901234567890,"s":"{,:}"}}"#; text.setSelectedRange(NSRange(location: 0, length: 0))
    check(text.formatJSON() && text.string == "{\n  \"b\": 1.10,\n  \"a\": [],\n  \"c\": {\n    \"x\": 12345678901234567890,\n    \"s\": \"{,:}\"\n  }\n}", "格式化 JSON")
    text.string = "{oops"; check(!text.formatJSON() && text.string == "{oops", "坏 JSON 不改动")
    // 重命名不被自动标题覆盖，清空后恢复
    text.string = "新的内容在这里"; text.didChangeText(); model.flush()
    model.rename(fresh, "我起的名字"); text.insertText("再加点", replacementRange: NSRange(location: 0, length: 0)); model.flush()
    check(model.current?.title == "我起的名字", "手动标题保留")
    model.rename(fresh, ""); check(model.current?.title == "再加点新的内容在这里", "清空后恢复自动标题")
    // 私人
    model.toggleShare(fresh)
    check(try! readDrafts(store, ["read", model.current!.shortID]).items.isEmpty, "转私人后 CLI 读不到")
    check(!FileManager.default.fileExists(atPath: store.history(fresh).path) || (try! FileManager.default.contentsOfDirectory(atPath: store.history(fresh).path)).isEmpty, "历史版本已清")
    model.toggleShare(fresh)
    check(try! readDrafts(store, ["read", model.current!.shortID]).items.count == 1, "转回后可读")
    // 归档与撤销
    model.archive(fresh)
    check(model.selection != fresh && model.drafts.first { $0.id == fresh }!.archived, "归档后切到别的稿")
    model.runToast(); check(model.selection == fresh && !model.current!.archived, "撤销归档")
    // 删除与撤销：撤销前文件不动
    model.trash(fresh)
    check(!model.drafts.contains { $0.id == fresh } && FileManager.default.fileExists(atPath: store.body(fresh).path), "提示期内文件还在")
    model.runToast(); check(model.selection == fresh, "撤销删除")
    // 搜索
    model.query = "薄荷"; spin(0.3)
    check(model.ordered.count == 2, "全文搜索命中 \(model.ordered.count)")
    try shot("search")
    model.query = ""; spin(0.3)
    // 大文本
    let big = (0..<50000).map { "\"key\($0)\": \"value \($0)\"," }.joined(separator: "\n")
    let t0 = Date()
    model.create(shared: true, body: big); spin(0.05)
    let opened = Date().timeIntervalSince(t0)
    let t1 = Date()
    text.insertText("x", replacementRange: NSRange(location: 700_000, length: 0)); model.flush()
    print(String(format: "5 万行 %.1f MB：打开 %.0f ms，输入并保存 %.0f ms", Double(big.utf8.count) / 1e6, opened * 1000, Date().timeIntervalSince(t1) * 1000))
    let t2 = Date(); text.setSelectedRange(NSRange(location: 700_000, length: 0)); text.insertNewline(nil)
    let enter = Date().timeIntervalSince(t2)
    check(model.pane!.ruler.starts.count == 50001 && enter < 0.05, "大文本按回车 \(Int(enter * 1000)) ms，行号当场更新"); model.flush()
    try shot("big")
    model.archive(model.selection!); model.hush()
    // 磁盘写失败要报出来
    model.select(first); spin()
    try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: store.drafts.path)
    text.insertText("Z", replacementRange: NSRange(location: 0, length: 0))
    check(!model.flush() && model.unsaved && model.failing, "写失败时保留未保存状态")
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: store.drafts.path)
    check(model.flush() && disk(first).hasPrefix("Z"), "恢复后补存")
    text.undoManager?.undo(); model.flush(); model.hush()
    model.archive(fresh); model.hush()
    model.select(first); spin(0.3)
    text.setSelectedRange(NSRange(location: 0, length: 0))

    let themes = NSApp.mainMenu?.item(withTitle: "显示")?.submenu?.item(withTitle: "主题")?.submenu?.items ?? []
    let names = ["蓝猫", "荷塘", "花见", "小鲸鱼", "好梦", "星际", "芒种", "像素", "素纸"]
    check(themes.map(\.title) == names && Theme.allCases.map(\.name) == names, "主题菜单与设置顺序一致")
    let paper = Theme.allCases.prefix(6).map { $0.palette($0 == .night).side }
    check(paper == [0xFFF0BD, 0xDCEDCF, 0xFFE2DE, 0xD8EEFF, 0xEAE0FF, 0x272745], "六款插画沿用便笺的默认纸色")
    let beforeTheme = text.string
    for (index, theme) in Theme.allCases.enumerated() {
        if themes.indices.contains(index), let action = themes[index].action {
            let item = themes[index]
            check(NSApp.sendAction(action, to: item.target, from: item) && model.prefs.theme == theme, "菜单切换到\(theme.name)")
            for entry in themes { _ = app.validateMenuItem(entry) }
            check(themes.filter { $0.state == .on } == [item], "菜单只勾选当前主题")
        }
        for dark in [false, true] {
            model.prefs.look = dark ? .dark : .light
            model.applyLook()
            try shot(theme.rawValue + (dark ? "-dark" : "-light"))
            let saved = Prefs.load(home.appendingPathComponent("settings.json"))
            check(saved?.theme == theme && saved?.look == model.prefs.look && model.dark == dark, "\(theme.name) 外观选择持久化")
            check(text.palette.page == theme.palette(dark).page && text.string == beforeTheme && !model.unsaved,
                  "\(theme.name) 只更新配色，正文不变")
        }
    }
    // 系统光标取 usedRect，首行、正文和回车后的空行都应随字号缩放，不占用行距。
    let sample = Pane(UUID(), body: "\n1. 交付\n", kind: .text)
    sample.scroll.frame = window.contentView!.bounds
    var style = prefs
    for face in Face.allCases {
        for size in [10.0, 17, 23, 48] {
            style.face = face; style.fontSize = size
            sample.style(style, true)
            let layout = sample.text.even
            layout.ensureLayout(for: sample.text.textContainer!)
            let first = layout.lineFragmentUsedRect(forGlyphAt: 0, effectiveRange: nil)
            let body = layout.lineFragmentUsedRect(forGlyphAt: 1, effectiveRange: nil)
            let last = layout.extraLineFragmentUsedRect
            let name = "\(face.rawValue) \(Int(size)) 号"
            check([first, body, last].allSatisfy { abs($0.height - size * 1.1) < 0.01 }, "\(name) 光标高度为字号的 1.1 倍")
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: "交付", attributes: [.font: face.font(size)]))
            let center = layout.baseline - CTLineGetBoundsWithOptions(line, .useGlyphPathBounds).midY
            check(abs(body.midY - layout.height - center) < 1, "\(name) 光标相对文字居中")
            check(abs(body.midY - first.midY - layout.height) < 0.01 && abs(last.midY - body.midY - layout.height) < 0.01, "\(name) 空行光标间距不变")
        }
    }

    // 打字时视图不能抖：拼音、上屏、中英文混排、表情都不该改变行高、滚动位置和下一行的位置
    let keep = model.selection
    let story = (1...120).map { $0 % 3 == 0 ? "" : "第 \($0) 段 green_leaf 观察" }.joined(separator: "\n") + "\n"
    model.create(shared: true, body: story); spin(0.3)
    let pad = model.pane!, even = pad.text.even
    func place() -> [CGFloat] {
        let at = max(0, min(pad.text.selectedRange().location, (pad.text.string as NSString).length) - 1)
        let row = even.lineFragmentRect(forGlyphAt: even.glyphIndexForCharacter(at: at), effectiveRange: nil)
        return [row.minY, row.height, even.location(forGlyphAt: even.glyphIndexForCharacter(at: at)).y, pad.scroll.contentView.bounds.minY, pad.text.frame.height]
    }
    let anywhere = NSRange(location: NSNotFound, length: 0)
    for face in Face.allCases {
        for size in [10.0, 17, 23, 48] {
            model.prefs.face = face; model.prefs.fontSize = size
            for (name, at) in [("文末", (pad.text.string as NSString).length), ("中部空行", (pad.text.string as NSString).range(of: "第 61 段").location - 1)] {
                pad.text.setSelectedRange(NSRange(location: at, length: 0)); pad.text.scrollRangeToVisible(pad.text.selectedRange()); spin(0.05)
                pad.text.insertText("\n我", replacementRange: anywhere); spin(0.01)      // 每轮都从只有中文的新行开始，最容易暴露行高变化
                let still = place(); var moved = [String]()
                for (marked, s) in [(true, "n"), (true, "ni"), (false, "你"), (false, " "), (false, "a"), (true, "h"), (false, "好"), (false, "😀")] {
                    if marked { pad.text.setMarkedText(s, selectedRange: NSRange(location: (s as NSString).length, length: 0), replacementRange: anywhere) }
                    else { pad.text.insertText(s, replacementRange: anywhere) }
                    spin(0.005)
                    if zip(place(), still).contains(where: { abs($0 - $1) > 0.01 }) { moved.append(s) }
                }
                check(moved.isEmpty, "\(face.rawValue) \(Int(size)) 号在\(name)打字时跳动：\(moved)")
            }
        }
    }
    model.prefs.face = .system; model.prefs.fontSize = 17; spin(0.6)
    // 行号当场跟上，不等自动保存
    let ruler = pad.ruler!
    func right() -> Bool { let s = pad.text.string as NSString; return ruler.starts == [0] + LineRuler.breaks(s, NSRange(location: 0, length: s.length)) }
    pad.text.setSelectedRange(NSRange(location: (pad.text.string as NSString).length, length: 0)); spin(0.05)
    for _ in 0..<3 {
        let lines = ruler.starts.count
        pad.text.insertNewline(nil)
        check(ruler.starts.count == lines + 1 && right(), "文末按回车，行号当场加一")
        spin(0.1)       // 远早于 0.45 秒后的自动保存
        check(ruler.painted == lines + 1, "新行号已经画到屏幕上：应到 \(lines + 1)，实际 \(ruler.painted)")
        pad.text.deleteBackward(nil); check(ruler.starts.count == lines && right(), "删掉换行，行号当场减一")
        pad.text.insertNewline(nil)
    }
    // 随机增删、替换、撤销后，逐段更新的结果要和整篇重数一致
    var dice = SystemRandomNumberGenerator(), wrong = 0
    for step in 0..<400 {
        let length = (pad.text.string as NSString).length, at = Int.random(in: 0...length, using: &dice)
        let cut = NSRange(location: at, length: Int.random(in: 0...min(40, length - at), using: &dice))
        if step % 9 == 8 { pad.text.undoManager?.undo() } else if step % 9 == 7 { pad.text.setSelectedRange(cut); pad.text.setMarkedText("pin\nyin", selectedRange: NSRange(location: 0, length: 0), replacementRange: cut); pad.text.unmarkText() }
        else { pad.text.insertText(["", "\n", "a\n\nb", "中文", "\n\n\n", "x"].randomElement(using: &dice)!, replacementRange: cut) }
        if !right() { wrong += 1 }
        if step % 40 == 0 { spin(0.001) }
    }
    check(wrong == 0, "随机编辑后行号算错 \(wrong) 次")
    spin(0.6)
    var recycled = [String]()
    model.recycle = { recycled.append(try String(contentsOf: $0, encoding: .utf8)); try FileManager.default.removeItem(at: $0) }
    let gone = model.selection!, goneBody = pad.text.string
    model.trash(gone); model.hush()
    check(recycled == [goneBody] && store.text(gone) == nil, "删除时正文完整进废纸篓")
    if let keep { model.select(keep) }; spin(0.2)

    // 字体字号要带动整个界面：量一行标题的实际高度，不只看编辑区
    model.prefs.theme = .field; model.prefs.look = .light; model.applyLook()
    func rowHeight() -> CGFloat { let v = NSHostingView(rootView: DraftRow(draft: model.current!).environmentObject(model).frame(width: 240)); return v.fittingSize.height }
    var heights = [CGFloat]()
    for size in [10.0, 17, 23, 30, 48] {
        model.prefs.fontSize = size; heights.append(rowHeight())
        try shot("size-\(Int(size))")
    }
    check(heights[0] < heights[1] && heights[1] < heights[2] && heights[2] < heights[3], "侧栏随字号变大 \(heights)")
    check(heights[4] <= heights[1] * 1.75, "超大字号时侧栏有上限 \(heights)")
    model.prefs.fontSize = 23
    for face in Face.allCases { model.prefs.face = face; try shot("face-\(face.rawValue)") }
    model.prefs.face = .system; model.prefs.fontSize = 17
    // 极窄窗口、超大字号、收放侧栏时，正文必须仍可见，侧栏首选宽度不能被覆盖。
    let width = model.prefs.sidebarWidth
    model.prefs.sidebarWidth = 420; model.prefs.fontSize = 48
    window.setFrame(NSRect(x: 50, y: 40, width: 620, height: 440), display: true)
    spin(0.25)
    check(text.visibleRect.width >= 380 && text.visibleRect.height > 280, "小窗口仍有可用编辑区 \(text.visibleRect)")
    check(model.prefs.sidebarWidth == 420, "临时收窄不改侧栏设置")
    try shot("compact")
    model.prefs.sidebar = false; spin(0.2)
    check(abs(model.pane!.scroll.frame.width - window.frame.width) < 2, "收起侧栏后正文撑满窗口")
    model.prefs.sidebar = true; window.setFrame(small, display: true); spin(0.25)
    check(abs(model.pane!.scroll.frame.width - (window.frame.width - 420)) < 2, "恢复窗口后记住侧栏宽度")
    model.prefs.sidebarWidth = 210; model.prefs.fontSize = 23; model.prefs.theme = .plain; model.prefs.look = .dark
    model.applyLook()
    let caret = (text.string as NSString).range(of: "给薄荷浇水")
    if caret.location != NSNotFound { text.setSelectedRange(NSRange(location: NSMaxRange(caret), length: 0)) }
    try shot("plain-23")
    model.prefs.sidebarWidth = width; model.prefs.fontSize = 17
    // 设置面板单独渲染
    model.prefs.theme = .cat; model.prefs.look = .light; model.applyLook()
    let panel = NSHostingView(rootView: SettingsView().environmentObject(model).background(Color(nsColor: .windowBackgroundColor)))
    let holder = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 480), styleMask: .borderless, backing: .buffered, defer: false)
    holder.isRestorable = false; holder.ignoresMouseEvents = true; holder.alphaValue = 0
    holder.animationBehavior = .none; holder.orderBack(nil)
    holder.contentView = panel; panel.setFrameSize(panel.fittingSize); holder.setContentSize(panel.fittingSize); spin(0.3)
    try capture(panel, name: "settings")
    model.prefs.theme = .night; model.prefs.look = .dark; model.applyLook()
    spin(0.25)
    try capture(panel, name: "settings-dark")
    // 真实分发点击，检查每张卡片的可点区域、正文颜色以及选区。
    let selected = text.selectedRange()
    func click(_ x: CGFloat, _ y: CGFloat) {
        let center = NSPoint(x: x, y: y)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            holder.sendEvent(NSEvent.mouseEvent(with: type, location: panel.convert(center, to: nil), modifierFlags: [],
                                                 timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: holder.windowNumber,
                                                 context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!)
        }
        spin()
    }
    for (i, theme) in Theme.allCases.enumerated() {
        click(CGFloat(83 + 137 * (i % 3)), CGFloat(104 + 86 * (i / 3)))
        check(model.prefs.theme == theme && text.palette.page == theme.palette(true).page, "点选\(theme.name)后更新编辑区")
        check(text.selectedRange() == selected && model.prefs.look == .dark && !model.prefs.motion, "切换主题保留光标、深浅色和动画设置")
    }
    try testThemeColors(model, panel: panel, click: click, shot: shot)
    holder.orderOut(nil)

    // 文字对比度
    func lum(_ c: Int) -> Double {
        func f(_ v: Int) -> Double { let x = Double(v & 255) / 255; return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        return 0.2126 * f(c >> 16) + 0.7152 * f(c >> 8) + 0.0722 * f(c)
    }
    func ratio(_ a: Int, _ b: Int) -> Double { let x = lum(a), y = lum(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05) }
    func checkContrast(_ p: Palette, _ label: String, _ dark: Bool) {
        for (name, a, b, need) in [("正文", p.ink, p.page, 7.0), ("主题名称", p.ink, p.side, 7), ("选中标记", p.accent, p.side, 4.5),
                                  ("次要/侧栏", p.dim, p.side, 4.5), ("次要/选中行", p.dim, p.row, 4.5), ("搜索/选中行", p.accent, p.row, 4.5),
                                  ("强调", p.accent, p.page, 4.5), ("标记", p.mark, p.page, 4.5), ("选区", p.ink, p.row, 7)] {
            let r = ratio(a, b); if r < need { failures += 1; print(String(format: "✗ %@ %@ %@ 对比度 %.2f < %.1f", label, dark ? "深" : "浅", name, r, need)) }
        }
    }
    for dark in [false, true] {
        for theme in Theme.allCases { checkContrast(theme.palette(dark), theme.name, dark) }
        for preset in PaperColor.presets { checkContrast(dark ? preset.dark : preset.light, preset.name, dark) }
        for r in stride(from: 0, through: 255, by: 51) {
            for g in stride(from: 0, through: 255, by: 51) {
                for b in stride(from: 0, through: 255, by: 51) {
                    let sample = ColorSample(r << 16 | g << 8 | b)
                    checkContrast(sample.palette(dark), sample.hex, dark)
                }
            }
        }
    }
    check(app.applicationShouldTerminate(NSApp) == .terminateNow, "正常退出")
    try renderScenes(shots.appendingPathComponent("scenes.png").path)
}
MainActor.assumeIsolated {
    NSApplication.shared.setActivationPolicy(.prohibited)
    do { try run() } catch { failures += 1; print("✗ \(error)") }
}
print(failures == 0 ? "界面测试通过" : "失败 \(failures) 项")
exit(failures == 0 ? 0 : 1)

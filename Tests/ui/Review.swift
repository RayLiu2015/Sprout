import AppKit

/// 单独的临时资料库，包含磁盘故障模拟。所有删除都由测试替身接管。
@MainActor func reviewTests() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("sprout-review-" + UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let store = DraftStore(root: root)
    try store.prepare()
    let settings = root.appendingPathComponent("settings.json")
    let previous: [String: Theme] = ["field": .field, "sea": .sea, "cat": .cat, "night": .night, "pixel": .pixel, "plain": .plain]
    for (key, theme) in previous {
        let legacy: [String: Any] = ["theme": key, "look": "dark", "fontSize": 23, "motion": false]
        try JSONSerialization.data(withJSONObject: legacy).write(to: settings)
        let loaded = Prefs.load(settings)
        check(loaded?.theme == theme && loaded?.look == .dark && loaded?.fontSize == 23 && loaded?.motion == false &&
              loaded?.themeColors.isEmpty == true && loaded?.palette(true) == theme.palette(true),
              "升级后保留原有 \(key) 主题和独立外观选项")
    }
    let badColors: [String: Any] = ["cat": -1, "moon": 0x1000000, "frog": "green", "night": true, "sea": 0, "plain": 0x123456]
    for value in [badColors, "invalid"] as [Any] {
        try JSONSerialization.data(withJSONObject: ["theme": "plain", "fontSize": 21, "themeColors": value]).write(to: settings)
        let loaded = Prefs.load(settings)
        let valid = value is String ? [:] : ["plain": 0x123456, "sea": 0]
        check(loaded?.theme == .plain && loaded?.fontSize == 21 && loaded?.themeColors == valid,
              "跳过损坏的色值，保留有效颜色和其他偏好")
    }
    var prefs = Prefs()
    prefs.engine = .rules; prefs.motion = false
    try JSONEncoder().encode(prefs).write(to: root.appendingPathComponent("settings.json"))
    let model = AppModel(store: store)
    let initial = try model.open()
    check(initial.recovered == 0 && initial.unreadable == 0, "新资料库的空白稿不影响恢复计数")
    model.recycle = { try fm.removeItem(at: $0) }

    func blockWrites(_ body: () throws -> Void) throws {
        try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: store.drafts.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: store.drafts.path) }
        try body()
    }
    model.create(shared: true, body: "一株薄荷")
    let a = model.selection!
    try blockWrites {
        model.toggleShare(a)
        check(model.current?.shared == true, "写入失败不能显示已转为私人")
        check(model.toast?.text.contains("已标为私人") != true, "隐私状态未存盘时不报成功")
        model.togglePin(a)
        check(model.current?.pinned == false, "置顶失败时保留原状态")
        model.archive(a)
        check(model.selection == a && model.current?.archived == false, "归档失败时不切换草稿")
    }
    try blockWrites {
        model.create(shared: true, body: "从文本文件复制的内容", title: "清单")
        check(model.unsaved && model.failing && !model.flush(), "首次保存失败后保留未保存状态")
    }
    let imported = model.selection!
    check(model.flush() && store.text(imported) == "从文本文件复制的内容", "恢复写权限后补存首次写入")
    model.pane?.text.insertText("一段新文字", replacementRange: NSRange(location: 0, length: 0))
    model.toggleShare(imported)
    check(model.current?.shared == false && store.text(imported)?.hasPrefix("一段新文字") == true, "切换为私人同时保存正在编辑的内容")
    check(try! readDrafts(store, ["read", model.current!.shortID]).items.isEmpty, "私人内容对命令行不可见")
    model.toggleShare(imported)
    check(try! readDrafts(store, ["read", model.current!.shortID]).items.first?.text == store.text(imported), "转回可读时命令行可见最新正文")
    let history = store.history(imported)
    try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: history.path)
    model.toggleShare(imported)
    check(model.current?.shared == false && model.toast?.text.contains("未清理完") == true, "快照无法删除时保留私人标记并显示警告")
    check(try! readDrafts(store, ["read", "--date", dayKey(Date())]).items.allSatisfy { $0.id != model.current?.shortID }, "历史清理失败也不向命令行提供私人内容")
    try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: history.path)
    model.togglePin(imported)
    check(try! fm.contentsOfDirectory(atPath: history.path).isEmpty, "下次保存补清旧快照")

    // 回车不应落到上一次查询结果，标题和正文都可参与多词匹配。
    model.query = "薄荷"; spin(0.25)
    check(model.ordered == [a], "命中第一篇")
    model.query = "清单  新文字"; model.submitSearch(); spin(0.25)
    check(model.ordered == [imported] && model.selection == imported, "连续搜索后立即回车")
    check(model.pane?.text.selectedRange() == NSRange(location: 2, length: 3), "首词只在标题中时定位正文词")
    model.pane?.text.insertText("描述", replacementRange: model.pane!.text.selectedRange())
    model.flush(); spin(0.25)
    check(model.ordered.isEmpty, "编辑后刷新仍打开的搜索结果")
    model.query = "薄荷"; model.clearSearch(); spin(0.2)
    check(model.found == nil && model.ordered.count == 2, "清空查询后不被旧搜索结果覆盖")

    model.create(shared: true, body: "第一篇")
    let older = model.selection!
    model.create(shared: true, body: "第二篇")
    let newer = model.selection!
    model.archive(newer)
    model.archive(older)
    let diskArchive = try store.load().drafts.filter(\.archived)
    check(diskArchive.max { $0.archiveOrder < $1.archiveOrder }?.id == older &&
          Set(diskArchive.map(\.archiveOrder)).count == 2, "快速连续归档也保留先后顺序")
    model.reopenArchived()
    check(model.selection == older && model.current?.archived == false, "按归档时间恢复，不能按最后编辑时间")
    model.toggleShelf()
    check(model.selection == newer && model.shelf == .archive, "进入归档后显示归档正文")
    model.toggleShelf()
    check(model.selection == older, "从归档回来仍打开此前的草稿")
    let location = CursorPosition()
    let lineSample = "标题\n👨‍👩‍👦树" as NSString
    location.update(lineSample, location: lineSample.length, starts: [0, 3])
    check(location.line == 2 && location.column == 3, "光标列号按可见字符计算")
    location.update(String(repeating: "x", count: 10000) as NSString, location: 10000, starts: [0])
    check(location.line == 1 && location.column == nil, "超长单行不扫描整行")

    let name = "sprout-collision-" + UUID().uuidString
    let other = fm.temporaryDirectory.appendingPathComponent(name + ".txt")
    try Data("原来的文件".utf8).write(to: other, options: .withoutOverwriting)
    defer { try? fm.removeItem(at: other) }
    model.create(shared: false, body: "要移走的内容", title: name)
    let gone = model.selection!
    var staged: URL?
    model.recycle = { url in
        staged = url
        check((try? String(contentsOf: url, encoding: .utf8)) == "要移走的内容", "暂存文件保留全文")
        try fm.removeItem(at: url)
    }
    model.trash(gone); model.hush()
    check(staged != nil && store.text(gone) == nil, "删除成功后移走正文")
    check((try? String(contentsOf: other, encoding: .utf8)) == "原来的文件", "删除不覆盖同名临时文件")
    model.create(shared: false, body: "仍应保留的内容", title: name)
    let stays = model.selection!
    model.recycle = { url in staged = url; throw CocoaError(.fileWriteNoPermission) }
    model.trash(stays); model.hush()
    check(model.drafts.contains { $0.id == stays } && store.text(stays) == "仍应保留的内容", "移入废纸篓失败后保留原文")
    check(staged.map { !fm.fileExists(atPath: $0.path) } == true, "失败后不遗留私人草稿的临时副本")
    model.create(shared: false, body: "清单\n- 浇水")
    let list = model.selection!
    let editor = model.pane!.text
    editor.setSelectedRange(NSRange(location: 7, length: 0))
    editor.insertTab(nil)
    spin(0.7)
    check(!model.unsaved && store.text(list) == "清单\n    - 浇水", "缩进后自动保存")
    model.prefs.theme = .moon
    model.prefs.themeColor = 0x5E64DA
    model.prefs.theme = .cat
    model.prefs.themeColor = 0xBCF1E9
    check(editor.undoManager?.canUndo == true, "切换颜色保留编辑撤销记录")
    check(model.close(), "临时资料库可正常退出")
    let reopened = AppModel(store: store)
    _ = try reopened.open()
    check(reopened.pane(for: list).text.string == "清单\n    - 浇水", "重新打开保留列表缩进")
    check(reopened.prefs.theme == .cat && reopened.prefs.themeColor == 0xBCF1E9 &&
          reopened.pane(for: list).text.palette == PaperColor.presets[7].light, "重新打开后编辑区沿用纸色")
    reopened.prefs.theme = .moon
    check(reopened.prefs.themeColor == 0x5E64DA && reopened.pane(for: list).text.palette == ColorSample(0x5E64DA).palette(false),
          "重新打开后切换主题恢复自定色")
    check(reopened.drafts.contains { $0.id == imported && !$0.shared }, "重新打开后仍保留私人状态")
    check(reopened.drafts.contains { $0.id == newer && $0.archivedAt != nil }, "归档时间可以持久保存")
    check(reopened.drafts.contains { $0.id == stays } && !reopened.drafts.contains { $0.id == gone }, "重启后正确恢复移入废纸篓的结果")
    check(reopened.close(), "重启后可正常退出")

    let damaged = DraftStore(root: root.appendingPathComponent("damaged"))
    try damaged.prepare()
    try JSONEncoder().encode(prefs).write(to: damaged.root.appendingPathComponent("settings.json"))
    let damagedDraft = Draft()
    try damaged.save(damagedDraft, body: "原始正文")
    let invalid = Data([0xfe, 0xff, 0x01])
    try invalid.write(to: damaged.body(damagedDraft.id))
    let repair = AppModel(store: damaged)
    let status = try repair.open()
    check(status.unreadable == 1 && status.recovered == 0, "新建空白稿不会遮掩唯一一篇正文读取失败")
    check(repair.close() && (try? Data(contentsOf: damaged.body(damagedDraft.id))) == invalid, "无法读取的原文件不被覆盖")
}

import AppKit
import Combine
import SwiftUI

struct Prefs: Codable, Equatable {
    var theme = Theme.field
    var look = Look.system
    var face = Face.system
    var fontSize = 17.0
    var sidebar = true
    var sidebarWidth = 262.0
    var wrap = true
    var numbers = true
    var motion = true
    var engine = TitleEngine.local
    var last: UUID?

    /// 用默认值补齐缺的字段，以后加设置项时旧文件仍可读。
    static func load(_ url: URL) -> Prefs? {
        guard let data = try? Data(contentsOf: url), let saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let base = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(Prefs())) as? [String: Any],
              let merged = try? JSONSerialization.data(withJSONObject: base.merging(saved) { $1 }) else { return nil }
        return try? JSONDecoder().decode(Prefs.self, from: merged)
    }
}

struct Toast: Identifiable {
    let id = UUID()
    var text: String
    var action: String?
    var run: (() -> Void)?
}

@MainActor final class AppModel: ObservableObject {
    enum Shelf { case desk, archive }
    struct Group: Identifiable { let id: String; var drafts: [Draft] }

    let store: DraftStore
    @Published private(set) var drafts = [Draft]()
    @Published private(set) var selection: UUID?
    @Published var shelf = Shelf.desk
    @Published var query = ""
    @Published private(set) var found: [UUID: AttributedString]?     // nil 表示没在搜索
    @Published var prefs = Prefs() { didSet { if prefs != oldValue { prefsChanged(oldValue) } } }
    @Published var dark = false { didSet { if dark != oldValue { restyle() } } }
    @Published var active = true { didSet { if active { wake() } } }
    @Published private(set) var lively = true         // 停下一分钟后画面静止，省电
    @Published private(set) var toast: Toast?
    @Published private(set) var written = 0
    @Published var party: Date?
    @Published private(set) var unsaved = false
    @Published private(set) var titling = Set<UUID>()
    @Published var showSettings = false
    @Published var searchFocus = 0
    @Published var renameFocus = 0

    private var bodies = [UUID: String]()
    private var previews = [UUID: String]()
    private var onDisk = Set<UUID>()
    private var panes = [UUID: Pane]()
    private var recent = [UUID]()
    private var dirty = Set<UUID>()
    private var failed = Set<UUID>()     // 上次没写进磁盘，内容没变也要重试
    var failing: Bool { !failed.isEmpty }
    private var doomed = [UUID: (Draft, String)]()
    private var attempted = [UUID: Int]()
    private var titleQueue = [UUID]()
    private var titleRunning = false
    private var saveTimer: Timer?, idleTimer: Timer?, toastTimer: Timer?, restTimer: Timer?
    private var bag = Set<AnyCancellable>()
    private var today = dayKey(Date())

    init(store: DraftStore = .local) { self.store = store }
    var palette: Palette { prefs.theme.palette(dark) }
    var scale: CGFloat { Face.scale(prefs.fontSize) }
    /// 设置面板传 grow: false，只换字体不变大，否则拖字号滑块时面板会在鼠标下面跑
    func ui(_ size: CGFloat, _ weight: Font.Weight = .regular, grow: Bool = true) -> Font { prefs.face.ui(grow ? size * scale : size, weight) }
    func icon(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size * scale, weight: weight) }
    var current: Draft? { drafts.first { $0.id == selection } }
    var pane: Pane? { selection.flatMap { panes[$0] } }
    private var prefsURL: URL { store.root.appendingPathComponent("settings.json") }
    private var activityURL: URL { store.root.appendingPathComponent("activity.json") }

    // MARK: 启动
    func open() throws -> Int {
        try store.prepare()
        if let saved = Prefs.load(prefsURL) { prefs = saved }
        let loaded = try store.load()
        for draft in loaded.drafts {
            guard let body = store.text(draft.id) else { continue }
            bodies[draft.id] = body
            previews[draft.id] = preview(body, draft)
            onDisk.insert(draft.id)
        }
        drafts = loaded.drafts.filter { bodies[$0.id] != nil }
        if let data = try? Data(contentsOf: activityURL), let log = try? JSONDecoder().decode([String: Int].self, from: data) { written = log[today] ?? 0 }
        $query.debounce(for: .milliseconds(130), scheduler: RunLoop.main).removeDuplicates()
            .sink { [weak self] in self?.search($0) }.store(in: &bag)
        if let last = prefs.last, drafts.contains(where: { $0.id == last && !$0.archived }) { select(last) }
        else if let first = groups.first?.drafts.first { select(first.id) } else { create(shared: true) }
        return loaded.recovered + loaded.drafts.count - drafts.count
    }

    // MARK: 列表
    private func stamp(_ d: Draft) -> Date { d.edited ?? d.created }
    var groups: [Group] {
        if let found {
            let hits = drafts.filter { found[$0.id] != nil }.sorted { stamp($0) > stamp($1) }
            let desk = hits.filter { !$0.archived }, old = hits.filter(\.archived)
            return [Group(id: "草稿", drafts: desk), Group(id: "归档", drafts: old)].filter { !$0.drafts.isEmpty }
        }
        let list = drafts.filter { $0.archived == (shelf == .archive) }.sorted { stamp($0) > stamp($1) }
        let calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = beijing; return c }()
        var out = [Group]()
        func add(_ name: String, _ draft: Draft) {
            if let i = out.firstIndex(where: { $0.id == name }) { out[i].drafts.append(draft) } else { out.append(Group(id: name, drafts: [draft])) }
        }
        for d in list where d.pinned { add("置顶", d) }
        for d in list where !d.pinned && !(d.origin == "sublime" && d.edited == nil) {
            let age = calendar.dateComponents([.day], from: calendar.startOfDay(for: stamp(d)), to: calendar.startOfDay(for: Date())).day ?? 0
            add(age <= 0 ? "今天" : age == 1 ? "昨天" : age < 7 ? "近 7 天" : age < 30 ? "近 30 天" : "更早", d)
        }
        for d in list where !d.pinned && d.origin == "sublime" && d.edited == nil { add("从 Sublime 搬来", d) }
        return out
    }
    var ordered: [UUID] { groups.flatMap(\.drafts).map(\.id) }
    func snippet(_ d: Draft) -> AttributedString { found?[d.id] ?? AttributedString(previews[d.id] ?? "") }

    private func preview(_ body: String, _ d: Draft) -> String {
        var lines = body.prefix(900).split(separator: "\n").map { String($0).trimmed }.filter { !$0.isEmpty }
        if d.kind == .text { lines = lines.map { $0.strip(#"^(#{1,6}|>|[-*•+]( \[[ xX]\])?|\d{1,3}[.)、])\s*"#) }.filter { !$0.isEmpty } }
        // 标题已经写了首行，预览从下一行开始
        if d.kind != .json, let first = lines.first, d.titleSource == .rule || first == d.title { lines.removeFirst() }
        return lines.isEmpty ? "\(d.chars) 字" : String(lines.joined(separator: "  ").prefix(90))
    }

    private func search(_ raw: String) {
        let words = raw.trimmed.split(separator: " ").map(String.init)
        guard !words.isEmpty else { if found != nil { found = nil }; return }
        flush()
        var out = [UUID: AttributedString]()
        for draft in drafts {
            let body = bodies[draft.id] ?? ""
            guard words.allSatisfy({ draft.title.range(of: $0, options: .caseInsensitive) != nil || body.range(of: $0, options: .caseInsensitive) != nil }) else { continue }
            if let hit = words.lazy.compactMap({ body.range(of: $0, options: .caseInsensitive) }).first {
                let from = body.index(hit.lowerBound, offsetBy: -12, limitedBy: body.startIndex) ?? body.startIndex
                let to = body.index(hit.upperBound, offsetBy: 60, limitedBy: body.endIndex) ?? body.endIndex
                var line = AttributedString((from > body.startIndex ? "…" : "") + body[from..<to].split(whereSeparator: \.isWhitespace).joined(separator: " "))
                for word in words {
                    if let r = line.range(of: word, options: .caseInsensitive) {
                        line[r].foregroundColor = Color(palette.accent)
                        line[r].inlinePresentationIntent = .stronglyEmphasized
                    }
                }
                out[draft.id] = line
            } else { out[draft.id] = AttributedString(previews[draft.id] ?? "") }
        }
        found = out
    }

    // MARK: 选择与编辑
    func pane(for id: UUID) -> Pane {
        recent.removeAll { $0 == id }
        recent.append(id)
        if let ready = panes[id] { return ready }
        let made = Pane(id, body: bodies[id] ?? "", kind: drafts.first { $0.id == id }?.kind ?? .text)
        made.style(prefs, dark)
        made.text.changed = { [weak self] in self?.edited(id) }
        panes[id] = made
        if recent.count > 14, let old = recent.first(where: { $0 != selection && $0 != id && !dirty.contains($0) }) {
            panes[old] = nil
            recent.removeAll { $0 == old }
        }
        return made
    }
    func select(_ id: UUID, focus: Bool = true) {
        wake()
        if id != selection {
            leave()
            selection = id
            prefs.last = id
        }
        let pane = pane(for: id)
        if let word = query.trimmed.split(separator: " ").first, found != nil {
            let hit = (pane.text.string as NSString).range(of: String(word), options: .caseInsensitive)
            if hit.location != NSNotFound {
                DispatchQueue.main.async {
                    pane.text.setSelectedRange(hit)
                    pane.text.scrollRangeToVisible(hit)
                    pane.text.showFindIndicator(for: hit)
                }
            }
        }
        if focus { DispatchQueue.main.async { pane.text.window?.makeFirstResponder(pane.text) } }
    }
    private func leave() {
        guard let old = current else { return }
        flush()
        if !onDisk.contains(old.id), (panes[old.id]?.text.string ?? "").trimmed.isEmpty { forget(old.id) }   // 没写过字的空白稿
        else { considerTitle(old.id) }
    }
    private func forget(_ id: UUID) {
        drafts.removeAll { $0.id == id }
        panes[id] = nil; bodies[id] = nil; previews[id] = nil
        recent.removeAll { $0 == id }
        dirty.remove(id)
    }
    func step(_ way: Int) {
        let list = ordered
        guard !list.isEmpty else { return }
        let at = selection.flatMap(list.firstIndex(of:)) ?? (way > 0 ? -1 : 0)
        select(list[(at + way + list.count) % list.count])
    }
    func jump(_ n: Int) { if ordered.indices.contains(n) { select(ordered[n]) } }
    func create(shared: Bool, body: String = "", title: String? = nil) {
        query = ""; found = nil; shelf = .desk
        if body.isEmpty, let now = current, !now.archived, !onDisk.contains(now.id), (pane?.text.string ?? "").isEmpty {
            update(now.id) { $0.shared = shared }
            select(now.id)
            return
        }
        var draft = Draft()
        draft.shared = shared
        draft.title = "空白草稿"
        if let title { draft.title = title; draft.titleSource = .user }
        if !body.isEmpty { draft.touch(body) }
        bodies[draft.id] = body
        leave()
        selection = nil
        drafts.append(draft)
        if !body.isEmpty { persist(draft.id, body: body) }
        select(draft.id)
    }

    private func wake() {
        if !lively { lively = true }
        if let restTimer, restTimer.isValid { restTimer.fireDate = Date().addingTimeInterval(60); return }
        restTimer = .scheduledTimer(withTimeInterval: 60, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.lively = false } }
    }
    private func edited(_ id: UUID) {
        dirty.insert(id)
        wake()
        if !unsaved { unsaved = true }
        saveTimer?.invalidate()
        saveTimer = .scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in MainActor.assumeIsolated { _ = self?.flush() } }
        idleTimer?.invalidate()
        idleTimer = .scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.considerTitle(id) } }
    }
    /// 返回 false 表示还有内容没写进磁盘。
    @discardableResult func flush(force: Bool = false) -> Bool {
        for id in dirty {
            guard let pane = panes[id] else { dirty.remove(id); continue }
            if pane.text.hasMarkedText() { if force { pane.text.unmarkText() } else { edited(id); continue } }   // 输入法还没上屏
            var body = pane.text.string
            body.makeContiguousUTF8()                          // NSString 桥接过来的字符串逐字遍历很慢
            let before = bodies[id] ?? ""
            if body == before, !failed.contains(id) { dirty.remove(id); continue }
            if body.trimmed.isEmpty, !onDisk.contains(id) { bodies[id] = body; dirty.remove(id); continue }
            guard let i = drafts.firstIndex(where: { $0.id == id }) else { dirty.remove(id); continue }
            var draft = drafts[i]
            let grown = body.count - draft.chars
            draft.touch(body)
            if body.trimmed.isEmpty { draft.days = [:] }      // 清空正文时一并清掉历史版本
            pane.text.kind = draft.kind
            bodies[id] = body
            previews[id] = preview(body, draft)
            drafts[i] = draft
            if persist(id, body: body) { dirty.remove(id); failed.remove(id) } else { failed.insert(id); retry() }
            count(grown)
        }
        if unsaved != !dirty.isEmpty { unsaved = !dirty.isEmpty }
        return dirty.isEmpty
    }
    private func retry() {
        saveTimer?.invalidate()
        saveTimer = .scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in MainActor.assumeIsolated { _ = self?.flush() } }
    }
    @discardableResult private func persist(_ id: UUID, body: String?) -> Bool {
        guard let draft = drafts.first(where: { $0.id == id }) else { return true }
        do {
            if body != nil || onDisk.contains(id) { try store.save(draft, body: body) }
            if body != nil { onDisk.insert(id) }
            return true
        } catch {
            say("没能存到磁盘：\(error.localizedDescription)")
            return false
        }
    }
    /// 大段粘贴不算写作量
    private func count(_ grown: Int) {
        let day = dayKey(Date())
        if day != today { today = day; written = 0 }
        guard grown > 0 else { return }
        written += min(grown, 200)
        try? JSONEncoder().encode([today: written]).write(to: activityURL, options: .atomic)
    }
    func refreshDay() { if dayKey(Date()) != today { count(0) }; objectWillChange.send() }

    // MARK: 单篇操作
    private func update(_ id: UUID, _ change: (inout Draft) -> Void) {
        guard let i = drafts.firstIndex(where: { $0.id == id }) else { return }
        change(&drafts[i])
        persist(id, body: nil)
    }
    func rename(_ id: UUID, _ raw: String) {
        let name = raw.trimmed
        let body = bodies[id] ?? ""
        update(id) { d in
            if name.isEmpty { d.titleSource = .rule; d.titledAt = 0; d.title = ruleTitle(body, kind: d.kind) }
            else if name != d.title { d.titleSource = .user; d.title = name }
        }
        if name.isEmpty { attempted[id] = nil; considerTitle(id) }
    }
    func togglePin(_ id: UUID) { update(id) { $0.pinned.toggle() } }
    func toggleShare(_ id: UUID) {
        flush(force: true)
        guard let now = drafts.first(where: { $0.id == id }) else { return }
        let body = bodies[id] ?? ""
        update(id) { d in
            d.shared.toggle()
            d.days = [:]
            if d.shared, let e = d.edited, !body.trimmed.isEmpty { d.days[dayKey(e)] = e }
        }
        if !now.shared { if onDisk.contains(id) { persist(id, body: body) } }
        say(now.shared ? "已标为私人，AI 读不到了，历史版本也已清除" : hasSecret(body) ? "AI 可以读这篇了。里面疑似有密钥，读取时会自动隐去" : "AI 可以读这篇了")
    }
    func archive(_ id: UUID) {
        guard let d = drafts.first(where: { $0.id == id }) else { return }
        flush(force: true)
        if !onDisk.contains(id) { return }
        let list = ordered
        if d.archived { update(id) { $0.archived = false }; say("已放回草稿"); return }
        update(id) { $0.archived = true }
        party = Date()
        if selection == id { moveOn(from: id, in: list) }
        say("已归档「\(d.title)」", "撤销") { [weak self] in self?.update(id) { $0.archived = false }; self?.shelf = .desk; self?.select(id) }
    }
    func reopenArchived() {
        guard let d = drafts.filter(\.archived).max(by: { stamp($0) < stamp($1) }) else { return say("归档里没有草稿") }
        update(d.id) { $0.archived = false }
        shelf = .desk
        select(d.id)
    }
    private func moveOn(from id: UUID, in list: [UUID]) {
        let at = list.firstIndex(of: id) ?? 0
        let rest = list.filter { x in x != id && drafts.contains { $0.id == x } }
        if let next = rest.indices.contains(at) ? rest[at] : rest.last { select(next) } else { create(shared: true) }
    }
    /// 撤销提示消失后才真正移走。移走的是一份 txt，在系统废纸篓里可以找回。
    func trash(_ id: UUID) {
        flush(force: true)
        guard let d = drafts.first(where: { $0.id == id }), onDisk.contains(id) else { return }
        settle()
        let list = ordered
        doomed[id] = (d, bodies[id] ?? "")
        drafts.removeAll { $0.id == id }
        if selection == id { selection = nil; moveOn(from: id, in: list) }
        say("已移到废纸篓「\(d.title)」", "撤销", keep: true) { [weak self] in
            guard let self, let (draft, _) = self.doomed.removeValue(forKey: id) else { return }
            self.drafts.append(draft)
            self.shelf = draft.archived ? .archive : .desk
            self.select(id)
        }
    }
    var recycle: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }      // 测试时换掉，不往真的废纸篓里放
    private func settle() {
        for (id, item) in doomed {
            doomed[id] = nil
            let name = item.0.title.replacingOccurrences(of: #"[/:\\\n]"#, with: " ", options: .regularExpression).trimmed
            let file = FileManager.default.temporaryDirectory.appendingPathComponent((name.isEmpty ? item.0.shortID : name) + ".txt")
            do {
                try Data(item.1.utf8).write(to: file, options: .atomic)
                try recycle(file)
                store.remove(id)
                forget(id)
                onDisk.remove(id)
            } catch {
                drafts.append(item.0)
                say("没能移到废纸篓，草稿已放回：\(error.localizedDescription)")
            }
        }
    }
    func copyReference(_ id: UUID) {
        flush(force: true)
        guard let d = drafts.first(where: { $0.id == id }), onDisk.contains(id) else { return }
        guard d.shared else { return say("这篇是私人草稿，AI 读不到。先改成「AI 可读」") }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("草稿「\(redact(d.title).text)」，用 ./sprout read \(d.shortID) 读取正文", forType: .string)
        say("已复制引用，可在源码目录用命令行读取这篇")
    }

    // MARK: 标题
    private var engineReady: Bool { prefs.engine == .local ? localModelReady() : prefs.engine == .claude ? claudePath != nil : false }
    func considerTitle(_ id: UUID, force: Bool = false) {
        guard let d = drafts.first(where: { $0.id == id }), onDisk.contains(id) else { return }
        if force {
            attempted[id] = nil
            let body = bodies[id] ?? ""
            update(id) { $0.titleSource = .rule; $0.titledAt = 0; $0.title = ruleTitle(body, kind: $0.kind) }
            if prefs.engine == .claude, !d.shared { return say("私人草稿不发给 Claude，已在本机起标题") }
        } else if d.titleSource == .user { return }
        guard engineReady, d.chars >= 12, d.shared || prefs.engine != .claude, attempted[id] != d.chars else { return }
        if !force, d.titleSource == .ai, abs(d.chars - d.titledAt) <= max(40, d.titledAt / 3) { return }
        if !titleQueue.contains(id) { titleQueue.append(id) }
        runTitles()
    }
    func titleEverything() { for id in ordered { if let d = drafts.first(where: { $0.id == id }), d.titleSource == .rule { considerTitle(id) } } }
    private func runTitles() {
        guard !titleRunning, !titleQueue.isEmpty else { return }
        titleRunning = true
        let id = titleQueue.removeFirst()
        let body = bodies[id] ?? "", engine = prefs.engine
        // 排队期间可能已改成私人或删除，出发前再核对一次
        guard let d = drafts.first(where: { $0.id == id }), d.titleSource != .user, d.shared || engine != .claude else { titleRunning = false; return runTitles() }
        titling.insert(id)
        attempted[id] = d.chars
        Task {
            let title = await smartTitle(body, engine: engine)
            titling.remove(id)
            if let title, let now = drafts.first(where: { $0.id == id }), now.titleSource != .user {
                withAnimation(.easeOut(duration: 0.25)) { update(id) { $0.title = title; $0.titleSource = .ai; $0.titledAt = d.chars } }
                if let now = drafts.first(where: { $0.id == id }) { previews[id] = preview(bodies[id] ?? "", now) }
            }
            titleRunning = false
            runTitles()
        }
    }

    // MARK: 导入导出
    func importSublime() {
        guard let url = Sublime.session, let items = try? Sublime.read(url) else { return say("没找到 Sublime 的会话文件") }
        flush(force: true)
        let time = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        var known = Set(bodies.values), added = [UUID](), locked = 0
        for (i, item) in items.enumerated() where !known.contains(item.text) {
            var d = Draft()
            d.created = time.addingTimeInterval(-Double(i))
            d.origin = "sublime"
            d.shared = !hasSecret(item.text)
            if let name = item.name { d.title = name; d.titleSource = .user }
            d.measure(item.text)
            known.insert(item.text)
            bodies[d.id] = item.text
            previews[d.id] = preview(item.text, d)
            drafts.append(d)
            guard persist(d.id, body: item.text) else { forget(d.id); return }
            if !d.shared { locked += 1 }
            added.append(d.id)
        }
        guard let first = added.first else { return say("Sublime 里的草稿都已经在这里了") }
        query = ""; found = nil; shelf = .desk
        select(first)
        say("搬来 \(added.count) 篇" + (locked > 0 ? "，其中 \(locked) 篇疑似含密钥，已标为私人" : "") + "。Sublime 里的原样没动")
        titleEverything()
    }
    func importFiles(_ urls: [URL]) {
        for url in urls {
            var encoding = String.Encoding.utf8
            guard let text = try? String(contentsOf: url, usedEncoding: &encoding) else { say("读不了 \(url.lastPathComponent)，它可能不是文本文件"); continue }
            create(shared: !hasSecret(text), body: text, title: url.lastPathComponent)
        }
    }

    // MARK: 外观与提示
    private func prefsChanged(_ old: Prefs) {
        wake()
        if let data = try? JSONEncoder().encode(prefs) { try? data.write(to: prefsURL, options: .atomic) }
        var a = old, b = prefs
        a.last = nil; b.last = nil; a.sidebar = b.sidebar; a.sidebarWidth = b.sidebarWidth; a.engine = b.engine; a.motion = b.motion
        if a != b { restyle() }
        if old.look != prefs.look { applyLook() }
        if old.engine != prefs.engine { attempted = [:]; titleQueue = [] ; titleEverything() }
    }
    func applyLook() {
        NSApp.appearance = prefs.look == .system ? nil : NSAppearance(named: prefs.look == .dark ? .darkAqua : .aqua)
        dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }
    private func restyle() { for pane in panes.values { pane.style(prefs, dark) } }
    func zoom(_ way: Double) { prefs.fontSize = way == 0 ? 17 : min(48, max(10, prefs.fontSize + way)) }

    func say(_ text: String, _ action: String? = nil, keep: Bool = false, run: (() -> Void)? = nil) {
        if !keep { settle() }
        toastTimer?.invalidate()
        withAnimation(.easeOut(duration: 0.2)) { toast = Toast(text: text, action: action, run: run) }
        toastTimer = .scheduledTimer(withTimeInterval: action == nil ? 3.5 : 6, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.hush() } }
    }
    func hush() { withAnimation(.easeIn(duration: 0.18)) { toast = nil }; settle() }
    func runToast() { let run = toast?.run; toastTimer?.invalidate(); run?(); withAnimation { toast = nil } }
    func close() -> Bool { let ok = flush(force: true); settle(); return ok }
}

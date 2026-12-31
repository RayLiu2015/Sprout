import AppKit
import Combine
import SwiftUI

struct Prefs: Codable, Equatable {
    var theme = Theme.field
    var themeColors: [String: Int] = [:]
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
        guard let data = try? Data(contentsOf: url), var saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let base = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(Prefs())) as? [String: Any] else { return nil }
        // 单个色值损坏时保留其他主题、外观和字号。
        let colors = saved["themeColors"] as? [String: Any] ?? [:]
        saved["themeColors"] = colors.compactMapValues { value -> Int? in
            guard let rgb = value as? Int, CFGetTypeID(value as CFTypeRef) != CFBooleanGetTypeID(),
                  (0...0xFFFFFF).contains(rgb) else { return nil }
            return rgb
        }
        guard let merged = try? JSONSerialization.data(withJSONObject: base.merging(saved) { $1 }),
              var prefs = try? JSONDecoder().decode(Prefs.self, from: merged) else { return nil }
        prefs.fontSize = min(48, max(10, prefs.fontSize.rounded()))
        prefs.sidebarWidth = min(420, max(210, prefs.sidebarWidth))
        return prefs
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
    @Published private(set) var drafts = [Draft]() {
        didSet { if !query.isEmpty { refreshSearch() } }
    }
    @Published private(set) var selection: UUID?
    @Published var shelf = Shelf.desk
    @Published var query = "" {
        didSet {
            if query != oldValue { refreshSearch() }
        }
    }
    @Published private(set) var found: [UUID: String]?     // nil 表示没在搜索
    private var searchTask: Task<Void, Never>?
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
    @Published private var failed = Set<UUID>()     // 上次没写进磁盘，内容没变也要重试
    private var pendingCleanup = Set<UUID>()
    var failing: Bool { !failed.isEmpty }
    private var doomed = [UUID: (Draft, String)]()
    private var attempted = [UUID: Date]()
    private var titleQueue = [UUID]()
    private var titleRunning = false
    private var saveTimer: Timer?, idleTimer: Timer?, toastTimer: Timer?, restTimer: Timer?
    private var today = dayKey(Date())

    init(store: DraftStore = .local) { self.store = store }
    var palette: Palette { prefs.palette(dark) }
    var scale: CGFloat { Face.scale(prefs.fontSize) }
    var toolbarHeight: CGFloat { 52 }
    var footerHeight: CGFloat { max(34, (30 * scale).rounded()) }
    /// 设置面板传 grow: false，只换字体不变大，否则拖字号滑块时面板会在鼠标下面跑
    func ui(_ size: CGFloat, _ weight: Font.Weight = .regular, grow: Bool = true) -> Font { prefs.face.ui(grow ? size * scale : size, weight) }
    func icon(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size * scale, weight: weight) }
    var current: Draft? { drafts.first { $0.id == selection } }
    var pane: Pane? { selection.flatMap { panes[$0] } }
    func canMove(_ id: UUID) -> Bool { onDisk.contains(id) || dirty.contains(id) }
    func canReference(_ draft: Draft) -> Bool {
        draft.shared && (draft.chars > 0 || dirty.contains(draft.id))
    }
    private var prefsURL: URL { store.root.appendingPathComponent("settings.json") }
    private var activityURL: URL { store.root.appendingPathComponent("activity.json") }

    // MARK: 启动
    func open() throws -> (recovered: Int, unreadable: Int) {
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
        let unreadable = loaded.drafts.count - drafts.count
        if let data = try? Data(contentsOf: activityURL), let log = try? JSONDecoder().decode([String: Int].self, from: data) { written = log[today] ?? 0 }
        if let last = prefs.last, drafts.contains(where: { $0.id == last && !$0.archived }) { select(last) }
        else if let first = groups.first?.drafts.first { select(first.id) } else { create(shared: true) }
        return (loaded.recovered, unreadable)
    }

    // MARK: 列表
    private func stamp(_ d: Draft) -> Date { d.edited ?? d.created }
    var searchWords: [String] { query.split(whereSeparator: \.isWhitespace).map(String.init) }
    private var previousDeskID: UUID?
    func toggleShelf() {
        query = ""
        if shelf == .desk {
            previousDeskID = selection
            shelf = .archive
            if let first = ordered.first { select(first) }
        } else {
            shelf = .desk
            if let id = previousDeskID, ordered.contains(id) { select(id) }
            else if let first = ordered.first { select(first) }
            else { create(shared: true) }
        }
    }
    var groups: [Group] {
        if let found {
            let hits = drafts.filter { found[$0.id] != nil }.sorted { stamp($0) > stamp($1) }
            let desk = hits.filter { !$0.archived }, old = hits.filter(\.archived)
            return [Group(id: "草稿", drafts: desk), Group(id: "归档", drafts: old)].filter { !$0.drafts.isEmpty }
        }
        if shelf == .archive {
            let list = drafts.filter(\.archived).sorted { $0.archiveOrder > $1.archiveOrder }
            return list.isEmpty ? [] : [Group(id: "已归档", drafts: list)]
        }
        let list = drafts.filter { !$0.archived }.sorted { stamp($0) > stamp($1) }
        let calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = beijing; return c }()
        var out = [Group]()
        func add(_ name: String, _ draft: Draft) {
            if let i = out.firstIndex(where: { $0.id == name }) { out[i].drafts.append(draft) } else { out.append(Group(id: name, drafts: [draft])) }
        }
        let start = calendar.startOfDay(for: Date())
        for d in list where d.pinned { add("置顶", d) }
        for d in list where !d.pinned && !(d.origin == "sublime" && d.edited == nil) {
            let age = calendar.dateComponents([.day], from: calendar.startOfDay(for: stamp(d)), to: start).day ?? 0
            add(age <= 0 ? "今天" : age == 1 ? "昨天" : age < 7 ? "近 7 天" : age < 30 ? "近 30 天" : "更早", d)
        }
        for d in list where !d.pinned && d.origin == "sublime" && d.edited == nil { add("从 Sublime 搬来", d) }
        return out
    }
    var ordered: [UUID] { groups.flatMap(\.drafts).map(\.id) }
    func snippet(_ d: Draft) -> AttributedString {
        guard let hit = found?[d.id] else { return AttributedString(previews[d.id] ?? "") }
        return highlighted(hit)
    }

    func highlighted(_ text: String) -> AttributedString {
        var label = AttributedString(text)
        guard found != nil else { return label }
        for word in searchWords {
            if let match = label.range(of: word, options: .caseInsensitive) {
                label[match].foregroundColor = Color(palette.accent)
                label[match].inlinePresentationIntent = .stronglyEmphasized
            }
        }
        return label
    }

    private func preview(_ body: String, _ d: Draft) -> String {
        var lines = body.prefix(900).split(separator: "\n").map { String($0).trimmed }.filter { !$0.isEmpty }
        if d.kind == .text { lines = lines.map { $0.strip(#"^(#{1,6}|>|[-*•+]( \[[ xX]\])?|\d{1,3}[.)、])\s*"#) }.filter { !$0.isEmpty } }
        // 标题已经写了首行，预览从下一行开始
        if d.kind != .json, let first = lines.first, d.titleSource == .rule || first == d.title { lines.removeFirst() }
        return lines.isEmpty ? "\(d.chars) 字" : String(lines.joined(separator: "  ").prefix(90))
    }

    func clearSearch() {
        if let current, found?[current.id] != nil { shelf = current.archived ? .archive : .desk }
        query = ""
    }

    func submitSearch(step: Int? = nil) {
        flush()
        if searchTask != nil {
            refreshSearch(immediate: true, selectResult: true, step: step)
        } else {
            chooseResult(step)
        }
    }
    private func chooseResult(_ step: Int?) {
        let list = ordered
        guard let first = list.first else { return }
        if let step {
            let at = selection.flatMap(list.firstIndex(of:)) ?? (step > 0 ? -1 : list.count)
            select(list[min(list.count - 1, max(0, at + step))], focus: false)
        } else {
            select(selection.flatMap { list.contains($0) ? $0 : nil } ?? first)
        }
    }

    // 连续输入时合并请求。回车和方向键立即执行最新查询，不从旧列表选中一篇。
    private func refreshSearch(immediate: Bool = false, selectResult: Bool = false, step: Int? = nil) {
        searchTask?.cancel()
        searchTask = nil
        let words = searchWords
        guard !words.isEmpty else {
            if found != nil { found = nil }
            return
        }
        searchTask = Task { [weak self] in
            if !immediate { try? await Task.sleep(for: .milliseconds(120)) }
            guard let self, !Task.isCancelled else { return }
            let hits = await Self.match(words, drafts: drafts, bodies: bodies, previews: previews)
            guard !Task.isCancelled else { return }
            found = hits
            searchTask = nil
            if selectResult { chooseResult(step) }
        }
    }

    // 在后台搜索不可变快照，配色留给实际可见的行。
    nonisolated private static func match(_ words: [String], drafts: [Draft], bodies: [UUID: String],
                                          previews: [UUID: String]) async -> [UUID: String] {
        var out = [UUID: String]()
        for draft in drafts {
            if Task.isCancelled { return [:] }
            let body = bodies[draft.id] ?? ""
            var first: Range<String.Index>?
            let matches = words.allSatisfy { word in
                if let hit = body.range(of: word, options: .caseInsensitive) {
                    if first == nil { first = hit }
                    return true
                }
                return draft.title.range(of: word, options: .caseInsensitive) != nil
            }
            guard matches else { continue }
            if let hit = first {
                let from = body.index(hit.lowerBound, offsetBy: -7, limitedBy: body.startIndex) ?? body.startIndex
                let to = body.index(hit.upperBound, offsetBy: 60, limitedBy: body.endIndex) ?? body.endIndex
                out[draft.id] = (from > body.startIndex ? "…" : "") + body[from..<to].split(whereSeparator: \.isWhitespace).joined(separator: " ")
            } else { out[draft.id] = previews[draft.id] ?? "" }
        }
        return out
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
        if found != nil, let hit = searchWords.lazy.map({ (pane.text.string as NSString).range(of: $0, options: .caseInsensitive) }).first(where: { $0.location != NSNotFound }) {
            let originalQuery = query
            DispatchQueue.main.async { [weak self] in
                guard self?.selection == id, self?.query == originalQuery,
                      NSMaxRange(hit) <= (pane.text.string as NSString).length else { return }
                pane.text.setSelectedRange(hit)
                pane.text.scrollRangeToVisible(hit)
                pane.text.showFindIndicator(for: hit)
            }
        }
        if focus {
            DispatchQueue.main.async { [weak self] in
                guard self?.selection == id else { return }
                pane.text.window?.makeFirstResponder(pane.text)
            }
        }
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
        failed.remove(id)
        pendingCleanup.remove(id)
        attempted[id] = nil
        titleQueue.removeAll { $0 == id }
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
        if !body.isEmpty {
            previews[draft.id] = preview(body, draft)
            if !persist(draft, body: body) {
                dirty.insert(draft.id)
                failed.insert(draft.id)
                unsaved = true
                retry()
            }
        }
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
            if body.trimmed.isEmpty, !onDisk.contains(id), !failed.contains(id) {
                bodies[id] = body
                dirty.remove(id)
                continue
            }
            guard let i = drafts.firstIndex(where: { $0.id == id }) else { dirty.remove(id); continue }
            var draft = drafts[i]
            let grown = body.count - draft.chars
            if body != before {
                draft.touch(body)
                if body.trimmed.isEmpty { draft.days = [:] }
                if pane.text.kind != draft.kind {
                    pane.text.kind = draft.kind
                    pane.text.scheduleHighlight()
                }
                bodies[id] = body
                previews[id] = preview(body, draft)
                drafts[i] = draft
                count(grown)
            }
            if persist(draft, body: body) {
                dirty.remove(id)
                if failed.contains(id) { failed.remove(id) }
            } else {
                failed.insert(id)
                retry()
            }
        }
        if unsaved != !dirty.isEmpty { unsaved = !dirty.isEmpty }
        return dirty.isEmpty
    }
    private func retry() {
        saveTimer?.invalidate()
        saveTimer = .scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in MainActor.assumeIsolated { _ = self?.flush() } }
    }
    private func persist(_ draft: Draft, body: String?) -> Bool {
        let id = draft.id
        guard body != nil || onDisk.contains(id) else { return true }
        do {
            let cleaned = try store.save(draft, body: body)
            onDisk.insert(id)
            if cleaned {
                pendingCleanup.remove(id)
            } else if pendingCleanup.insert(id).inserted {
                say("正文已保存，但旧快照未清理完。请检查磁盘权限。")
            }
            return true
        } catch {
            if !failed.contains(id) { say("未能保存，\(error.localizedDescription)") }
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
    /// 对用户可见的状态以写入成功为准，尤其不能在磁盘上仍可读取时显示为私人。
    @discardableResult private func update(_ id: UUID, body: String? = nil, _ change: (inout Draft) -> Void) -> Bool {
        guard let i = drafts.firstIndex(where: { $0.id == id }), !failed.contains(id) else { return false }
        var changed = drafts[i]
        change(&changed)
        guard persist(changed, body: body) else { return false }
        drafts[i] = changed
        if let text = bodies[id] { previews[id] = preview(text, changed) }
        return true
    }
    func rename(_ id: UUID, _ raw: String) {
        let name = raw.trimmed
        let body = bodies[id] ?? ""
        let saved = update(id) { d in
            if name.isEmpty { d.titleSource = .rule; d.titledAt = 0; d.title = ruleTitle(body, kind: d.kind) }
            else if name != d.title { d.titleSource = .user; d.title = name }
        }
        if saved && name.isEmpty { attempted[id] = nil; considerTitle(id) }
    }
    func togglePin(_ id: UUID) { update(id) { $0.pinned.toggle() } }
    func toggleShare(_ id: UUID) {
        guard let initial = drafts.first(where: { $0.id == id }) else { return }
        // 转私人时先关闭读取，再保存正在输入的内容。重新开放时要先保存最新正文。
        if !initial.shared && !flush(force: true) { return }
        guard let now = drafts.first(where: { $0.id == id }) else { return }
        let body = bodies[id] ?? ""
        let saved = update(id, body: !now.shared && onDisk.contains(id) ? body : nil) { d in
            d.shared.toggle()
            d.days = [:]
            if d.shared, let e = d.edited, !body.trimmed.isEmpty { d.days[dayKey(e)] = e }
        }
        guard saved else {
            say(now.shared ? "未能转为私人，原来的内容仍可被命令行读取" : "未能保存更改，草稿仍是私人状态")
            return
        }
        if now.shared {
            titleQueue.removeAll { $0 == id }
            guard flush(force: true) else {
                say("已转为私人，正文仍在重试保存")
                return
            }
            say(pendingCleanup.contains(id) ? "已转为私人，但旧快照未清理完。请检查磁盘权限。" : "已转为私人，历史快照已清除")
        } else {
            say(hasSecret(body) ? "已允许读取。检测到疑似密钥，请检查正文。" : "已允许 AI 读取这篇草稿")
        }
    }
    func archive(_ id: UUID) {
        guard flush(force: true), onDisk.contains(id), let d = drafts.first(where: { $0.id == id }) else { return }
        let list = ordered
        if d.archived {
            if restore(id) { say("已放回草稿") }
            return
        }
        guard update(id, { $0.archived = true; $0.archivedAt = Date().timeIntervalSince1970 }) else { return }
        party = Date()
        if selection == id { moveOn(from: id, in: list) }
        say("已归档「\(d.title)」", "撤销") { [weak self] in _ = self?.restore(id) }
    }
    @discardableResult private func restore(_ id: UUID) -> Bool {
        guard update(id, { $0.archived = false; $0.archivedAt = nil }) else { return false }
        query = ""; found = nil; shelf = .desk
        select(id)
        return true
    }
    func reopenArchived() {
        let last = drafts.filter(\.archived).max { $0.archiveOrder < $1.archiveOrder }
        guard let last else { return say("归档里没有草稿") }
        restore(last.id)
    }
    private func moveOn(from id: UUID, in list: [UUID]) {
        let at = list.firstIndex(of: id) ?? 0
        let rest = list.filter { x in x != id && drafts.contains { $0.id == x } }
        if let next = rest.indices.contains(at) ? rest[at] : rest.last { select(next) } else { create(shared: true) }
    }
    /// 撤销提示消失后才真正移走。移走的是一份 txt，在系统废纸篓里可以找回。
    func trash(_ id: UUID) {
        guard flush(force: true) else { return }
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
            let fm = FileManager.default
            let folder = fm.temporaryDirectory.appendingPathComponent("sprout-trash-" + UUID().uuidString)
            let safeName = name.isEmpty || name.utf8.count > 240 || name.hasPrefix(".") ? item.0.shortID : name
            let file = folder.appendingPathComponent(safeName + ".txt")
            do {
                try fm.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                defer { try? fm.removeItem(at: folder) }
                try Data(item.1.utf8).write(to: file, options: .atomic)
                try recycle(file)
                let cleaned = try store.remove(id)
                forget(id)
                onDisk.remove(id)
                if !cleaned { say("正文已移到废纸篓，但附属文件未清理完。请检查磁盘权限。") }
            } catch {
                drafts.append(item.0)
                say("没能移到废纸篓，草稿已放回：\(error.localizedDescription)")
            }
        }
    }
    func copyReference(_ id: UUID) {
        guard flush(force: true) else { return }
        guard let d = drafts.first(where: { $0.id == id }), onDisk.contains(id) else { return }
        guard d.shared else { return say("这篇是私人草稿，AI 读不到。先改成「AI 可读」") }
        guard bodies[id]?.trimmed.isEmpty == false else { return say("草稿还是空的，写点内容后再复制引用") }
        NSPasteboard.general.clearContents()
        let title = d.readableTitle(redactedBody: redact(bodies[id] ?? "").text, kind: d.kind)
        let appPath = Bundle.main.bundleURL.path
        let command: String
        if appPath == "/Applications/芒种草稿.app" {
            command = "/Applications/芒种草稿.app/Contents/MacOS/Sprout cli"
        } else if appPath == NSHomeDirectory() + "/Applications/芒种草稿.app" {
            command = "~/Applications/芒种草稿.app/Contents/MacOS/Sprout cli"
        } else {
            command = "./sprout"
        }
        NSPasteboard.general.setString("草稿「\(title)」，用 \(command) read \(d.shortID) 读取正文", forType: .string)
        say(command == "./sprout" ? "已复制引用，可在源码目录用命令行读取这篇" : "已复制引用，可用本机命令行读取这篇")
    }

    // MARK: 标题
    private var engineReady: Bool { prefs.engine == .local ? localModelReady() : prefs.engine == .claude ? claudePath != nil : false }
    func considerTitle(_ id: UUID, force: Bool = false) {
        guard let d = drafts.first(where: { $0.id == id }), onDisk.contains(id) else { return }
        if force {
            attempted[id] = nil
            let body = bodies[id] ?? ""
            guard update(id, { $0.titleSource = .rule; $0.titledAt = 0; $0.title = ruleTitle(body, kind: $0.kind) }) else { return }
            if prefs.engine == .claude, !d.shared { return say("私人草稿不发给 Claude，已在本机起标题") }
        } else if d.titleSource == .user { return }
        guard engineReady, d.chars >= 12, d.shared || prefs.engine != .claude, attempted[id] != stamp(d) else { return }
        if !force, d.titleSource == .ai, abs(d.chars - d.titledAt) <= max(40, d.titledAt / 3) { return }
        if !titleQueue.contains(id) { titleQueue.append(id) }
        runTitles()
    }
    func titleEverything() { for id in ordered { if let d = drafts.first(where: { $0.id == id }), d.titleSource == .rule { considerTitle(id) } } }
    private func runTitles() {
        guard !titleRunning, !titleQueue.isEmpty else { return }
        titleRunning = true
        Task {
            defer { titleRunning = false }
            while !titleQueue.isEmpty {
                let id = titleQueue.removeFirst()
                let engine = prefs.engine
                guard let d = drafts.first(where: { $0.id == id }), let body = bodies[id],
                      !dirty.contains(id), d.titleSource != .user, d.shared || engine != .claude else { continue }
                titling.insert(id)
                attempted[id] = stamp(d)
                let title = await smartTitle(body, engine: engine)
                titling.remove(id)
                // 生成期间，用户可能改了内容、手写了标题或切换了可读性和模型。
                guard let title, prefs.engine == engine, !dirty.contains(id),
                      let now = drafts.first(where: { $0.id == id }), now.titleSource != .user,
                      now.shared == d.shared, now.edited == d.edited, bodies[id] == body else { continue }
                withAnimation(.easeOut(duration: 0.25)) {
                    _ = update(id) { $0.title = title; $0.titleSource = .ai; $0.titledAt = d.chars }
                }
            }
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
            guard persist(d, body: item.text) else { forget(d.id); return }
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
    func runToast() { let run = toast?.run; toastTimer?.invalidate(); withAnimation { toast = nil }; run?() }
    func close() -> Bool { let ok = flush(force: true); settle(); return ok }
}

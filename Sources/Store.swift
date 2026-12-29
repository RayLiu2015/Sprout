import Foundation

let beijing = TimeZone(identifier: "Asia/Shanghai")!
func dayFormatter() -> DateFormatter {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.timeZone = beijing
    format.dateFormat = "yyyy-MM-dd"
    return format
}
private let dayLabel = dayFormatter()
func dayKey(_ date: Date) -> String { dayLabel.string(from: date) }

enum TitleSource: String, Codable { case rule, ai, user }

struct Draft: Codable, Identifiable, Equatable {
    var id = UUID()
    var created = Date()
    var edited: Date?                    // 正文最后编辑时间。导入的草稿为空，不冒充当天的工作记录
    var title = ""
    var titleSource = TitleSource.rule
    var titledAt = 0                     // 上次智能起标题时的字数
    var shared = true                    // AI 可读
    var pinned = false
    var archived = false
    var archivedAt: TimeInterval?       // 保留秒以下的精度，连续归档后重启也能按原顺序恢复
    var archiveOrder: TimeInterval { archivedAt ?? (edited ?? created).timeIntervalSince1970 }
    var origin: String?
    var kind = Kind.text
    var chars = 0
    var lines = 1
    var days = [String: Date]()          // 有每日末版的日期

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        created = try c.decode(Date.self, forKey: .created)
        edited = try c.decodeIfPresent(Date.self, forKey: .edited)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        titleSource = try c.decodeIfPresent(TitleSource.self, forKey: .titleSource) ?? .rule
        titledAt = try c.decodeIfPresent(Int.self, forKey: .titledAt) ?? 0
        shared = try c.decode(Bool.self, forKey: .shared)
        pinned = try c.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        archived = try c.decodeIfPresent(Bool.self, forKey: .archived) ?? false
        archivedAt = try c.decodeIfPresent(TimeInterval.self, forKey: .archivedAt)
        origin = try c.decodeIfPresent(String.self, forKey: .origin)
        kind = try c.decodeIfPresent(Kind.self, forKey: .kind) ?? .text
        chars = try c.decodeIfPresent(Int.self, forKey: .chars) ?? 0
        lines = try c.decodeIfPresent(Int.self, forKey: .lines) ?? 1
        days = try c.decodeIfPresent([String: Date].self, forKey: .days) ?? [:]
    }

    var shortID: String { String(id.uuidString.prefix(8)).lowercased() }

    /// 只更新由正文推导的字段，不动编辑时间。
    mutating func measure(_ body: String) {
        chars = body.count
        lines = body.utf8.reduce(1) { $1 == 10 ? $0 + 1 : $0 }
        kind = Kind.detect(body)
        if titleSource == .rule { title = ruleTitle(body, kind: kind) }
    }
    mutating func touch(_ body: String, at time: Date = Date()) {
        edited = time
        measure(body)
        guard shared else { return }
        days[dayKey(time)] = time
        let cutoff = dayKey(time.addingTimeInterval(-34 * 86400))
        days = days.filter { $0.key >= cutoff }
    }
}

/// 正文是独立的纯文本文件，元信息另存 JSON。应用打不开时，正文仍可直接用任何编辑器取回。
struct DraftStore {
    let root: URL
    static var local: DraftStore {
        if let path = ProcessInfo.processInfo.environment["SPROUT_PUBLIC_HOME"], !path.isEmpty {
            return DraftStore(root: URL(fileURLWithPath: path, isDirectory: true))
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return DraftStore(root: base.appendingPathComponent("Sprout-Public", isDirectory: true))
    }
    var drafts: URL { root.appendingPathComponent("Drafts", isDirectory: true) }
    func body(_ id: UUID) -> URL { drafts.appendingPathComponent(id.uuidString + ".txt") }
    func meta(_ id: UUID) -> URL { drafts.appendingPathComponent(id.uuidString + ".json") }
    func history(_ id: UUID) -> URL { root.appendingPathComponent("History/" + id.uuidString, isDirectory: true) }
    func snapshot(_ id: UUID, _ day: String) -> URL { history(id).appendingPathComponent(day + ".txt") }

    func prepare() throws {
        for folder in [root, drafts] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        }
    }

    /// 正文变化时传 body。元信息落盘后，即使旧快照清理失败，也不能回滚已生效的私人标记。
    @discardableResult func save(_ draft: Draft, body text: String?) throws -> Bool {
        if let text {
            let data = Data(text.utf8)
            try data.write(to: body(draft.id), options: .atomic)
            if draft.shared, let edited = draft.edited, draft.days[dayKey(edited)] != nil {
                try FileManager.default.createDirectory(at: history(draft.id), withIntermediateDirectories: true)
                try data.write(to: snapshot(draft.id, dayKey(edited)), options: .atomic)
            }
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(draft).write(to: meta(draft.id), options: .atomic)
        let directory = history(draft.id)
        do {
            let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            for name in names where name.matches(#"^\d{4}-\d\d-\d\d\.txt$"#) {
                if !draft.shared || draft.days[String(name.dropLast(4))] == nil {
                    try FileManager.default.removeItem(at: directory.appendingPathComponent(name))
                }
            }
            return true
        } catch CocoaError.fileReadNoSuchFile {
            return true
        } catch {
            return false
        }
    }

    func remove(_ id: UUID) throws -> Bool {
        let fm = FileManager.default
        try fm.removeItem(at: body(id))
        var cleaned = true
        for url in [meta(id), history(id)] {
            do { try fm.removeItem(at: url) }
            catch CocoaError.fileNoSuchFile { continue }
            catch { cleaned = false }
        }
        return cleaned
    }

    func text(_ id: UUID) -> String? { try? String(contentsOf: body(id), encoding: .utf8) }

    private func metadata(_ id: UUID) -> Draft? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: meta(id)),
              let draft = try? decoder.decode(Draft.self, from: data), draft.id == id else { return nil }
        return draft
    }

    /// 列出草稿与读取正文之间，编辑器可能切换了私人状态。取完正文再核对一次权限。
    func readableText(_ draft: Draft, day: String? = nil) -> String? {
        guard draft.shared else { return nil }
        let url = day.map { snapshot(draft.id, $0) } ?? body(draft.id)
        guard let raw = try? String(contentsOf: url, encoding: .utf8),
              let current = metadata(draft.id), current.shared else { return nil }
        if let day, current.days[day] == nil { return nil }
        return raw
    }

    /// 元信息损坏的草稿按「私人」恢复，避免误给 AI 读取。
    func load() throws -> (drafts: [Draft], recovered: Int) {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey]
        let files = try FileManager.default.contentsOfDirectory(at: drafts, includingPropertiesForKeys: keys,
                                                                options: .skipsHiddenFiles)
        var found = [Draft](), recovered = 0
        for file in files where file.pathExtension == "txt" {
            guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                  let info = try? file.resourceValues(forKeys: Set(keys)),
                  info.isRegularFile == true, info.isSymbolicLink != true else { continue }
            if let draft = metadata(id) {
                found.append(draft)
            } else {
                var draft = Draft()
                draft.id = id
                draft.shared = false
                draft.created = info.contentModificationDate ?? Date()
                draft.measure(text(id) ?? "")
                found.append(draft)
                recovered += 1
            }
        }
        return (found, recovered)
    }
}

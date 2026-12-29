import Foundation

struct Usage: Error { let message: String }

let readerHelp = """
sprout  只读读取芒种草稿里标为「AI 可读」的草稿，输出 JSON

  sprout list   [范围]                 标题清单，不含全文
  sprout read   [范围] [--max-chars N] 批量取正文，每篇默认最多 6000 字
  sprout read   <编号> [--from 行号] [--max-chars N]
                                       取单篇，默认最多 40000 字，未完时返回 nextLine
  sprout search <词>... [--any] [范围] 搜标题和正文，默认所有词都要出现

范围
  --days N          最近 N 天编辑过的最新版（含今天）
  --date YYYY-MM-DD 该日最后一次保存的版本，可回溯到最后编辑日前 35 天
  --archived        不带日期时，把归档的也算进来（带日期时默认包含）

日期按北京时间。私人草稿不会返回，疑似密钥的值会隐去。
"""

struct Output: Encodable {
    struct Hit: Encodable { var line: Int; var text: String }
    struct Item: Encodable {
        var id: String
        var title: String
        var kind: String
        var created: Date
        var editedAt: Date?
        var archived: Bool
        var origin: String?
        var chars: Int
        var lines: Int
        var preview: String?
        var text: String?
        var fromLine: Int?
        var nextLine: Int?
        var redacted: Int?
        var hits: [Hit]?
    }
    var status: String
    var items: [Item]
    var gaps: [String]
}

private func flat(_ text: String, _ limit: Int) -> String {
    String(text.prefix(limit * 3)).split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(limit).description
}

extension Draft {
    /// 规则标题可能截断字段值，先遮盖正文再提取，避免短片段绕过检测。
    func readableTitle(redactedBody: String, kind: Kind) -> String {
        if titleSource == .rule { return ruleTitle(redactedBody, kind: kind) }
        return redact(title).text
    }
}

func readDrafts(_ store: DraftStore, _ arguments: [String], now: Date = Date()) throws -> Output {
    var words = [String](), days: Int?, date: String?, archived = false, any = false, from = 1, limit: Int?
    var args = arguments.makeIterator()
    let command = args.next() ?? "list"
    func number(_ name: String, _ range: ClosedRange<Int>) throws -> Int {
        guard let raw = args.next(), let n = Int(raw), range.contains(n) else { throw Usage(message: "\(name) 需要 \(range.lowerBound) 到 \(range.upperBound) 的整数") }
        return n
    }
    while let arg = args.next() {
        switch arg {
        case "--days": days = try number(arg, 1...3650)
        case "--from": from = try number(arg, 1...10_000_000)
        case "--max-chars": limit = try number(arg, 1...10_000_000)
        case "--date":
            guard let raw = args.next(), let parsed = dayFormatter().date(from: raw), dayKey(parsed) == raw, raw <= dayKey(now)
            else { throw Usage(message: "--date 需要不晚于今天的 YYYY-MM-DD") }
            date = raw
        case "--archived": archived = true
        case "--any": any = true
        default:
            if arg.hasPrefix("--") { throw Usage(message: "不认识的参数 \(arg)") }
            words.append(arg)
        }
    }
    guard ["list", "read", "search"].contains(command) else { throw Usage(message: "不认识的命令 \(command)") }
    guard days == nil || date == nil else { throw Usage(message: "--days 和 --date 只能用一个") }
    if command == "search", words.isEmpty { throw Usage(message: "search 需要至少一个词") }
    if command == "list", !words.isEmpty { throw Usage(message: "list 不接受关键词，请用 search") }
    if command == "read", words.count > 1 { throw Usage(message: "read 一次取一篇，或用 --days、--date 批量取") }

    let (all, recovered) = try store.load()
    var gaps = recovered > 0 ? ["\(recovered) 篇草稿的信息文件损坏，已按私人处理，未返回"] : []
    var pool = all.filter(\.shared)
    let wanted = command == "read" ? words.first?.lowercased() : nil
    if let wanted {
        guard wanted.count >= 4 else { throw Usage(message: "编号至少写 4 位") }
        pool = pool.filter { $0.id.uuidString.lowercased().hasPrefix(wanted) }
        if pool.count > 1 { throw Usage(message: "编号 \(wanted) 对应多篇，请多写几位") }
        if pool.isEmpty { gaps.append("没有编号为 \(wanted) 的可读草稿，可能已删除或标为私人") }
    } else if date == nil, days == nil, !archived {
        pool = pool.filter { !$0.archived }
    }
    if let days {
        let since = dayKey(now.addingTimeInterval(-86400 * Double(days - 1)))
        pool = pool.filter { $0.edited.map { dayKey($0) >= since } ?? false }
    }

    var items = [Output.Item]()
    for draft in pool {
        var time = draft.edited
        if let date {
            guard let saved = draft.days[date] else { continue }
            time = saved
        }
        guard let raw = store.readableText(draft, day: date) else {
            gaps.append("草稿 \(draft.shortID) 的正文不可读或权限已变化")
            continue
        }
        guard !raw.trimmed.isEmpty else { continue }
        let (body, hidden) = redact(raw)
        let count = date == nil ? draft.chars : raw.count
        let kind = date == nil ? draft.kind : Kind.detect(raw)
        let title = draft.readableTitle(redactedBody: body, kind: kind)
        var item = Output.Item(id: draft.shortID, title: title, kind: kind.rawValue, created: draft.created,
                               editedAt: time, archived: draft.archived, origin: draft.origin, chars: count,
                               lines: raw.utf8.reduce(1) { $1 == 10 ? $0 + 1 : $0 })
        if hidden > 0 { item.redacted = hidden }
        switch command {
        case "list": item.preview = flat(body, 120)
        case "read":
            let budget = limit ?? (wanted == nil ? 6000 : 40000)
            let lines = body.split(separator: "\n", omittingEmptySubsequences: false)
            let start = wanted == nil ? 1 : from
            guard start <= lines.count else { throw Usage(message: "这篇只有 \(lines.count) 行") }
            var used = 0, taken = [Substring](), next = start
            for line in lines[(start - 1)...] {
                if used + line.count > budget {
                    // 单行就超出预算时截断该行，保证每次都有进展
                    if taken.isEmpty { taken.append(line.prefix(budget)); next += 1; gaps.append("草稿 \(draft.shortID) 第 \(start) 行过长，只返回前 \(budget) 字") }
                    break
                }
                used += line.count + 1
                taken.append(line)
                next += 1
            }
            item.text = taken.joined(separator: "\n")
            item.fromLine = start
            if next <= lines.count { item.nextLine = next }
        default:
            let title = item.title
            let contains = { (text: String, word: String) in text.range(of: word, options: .caseInsensitive) != nil }
            let found = words.map { contains(title, $0) || contains(body, $0) }
            guard any ? found.contains(true) : !found.contains(false) else { continue }
            var hits = [Output.Hit]()
            for (index, line) in body.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let text = String(line)
                guard let spot = words.lazy.compactMap({ text.range(of: $0, options: .caseInsensitive) }).first else { continue }
                let begin = text.index(spot.lowerBound, offsetBy: -60, limitedBy: text.startIndex) ?? text.startIndex
                hits.append(.init(line: index + 1, text: String(text[begin...].prefix(200)).trimmed))
                if hits.count == 8 { break }
            }
            item.hits = hits
        }
        items.append(item)
    }
    items.sort { ($0.editedAt ?? $0.created) > ($1.editedAt ?? $1.created) }
    return Output(status: gaps.isEmpty ? (items.isEmpty ? "empty" : "found") : "partial", items: items, gaps: gaps)
}

func runReader(_ arguments: [String]) -> Int32 {
    if let first = arguments.first, ["-h", "--help", "help"].contains(first) { print(readerHelp); return 0 }
    // 省略命令时按 list 处理：sprout --days 7
    let full = arguments.first?.hasPrefix("--") == true ? ["list"] + arguments : arguments
    do {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            let format = ISO8601DateFormatter()
            format.timeZone = beijing
            var box = encoder.singleValueContainer()
            try box.encode(format.string(from: date))
        }
        FileHandle.standardOutput.write(try encoder.encode(readDrafts(.local, full)) + Data("\n".utf8))
        return 0
    } catch let problem as Usage {
        fputs(problem.message + "\n\n" + readerHelp + "\n", stderr)
        return 2
    } catch {
        fputs("草稿目录不可读，请先打开一次芒种草稿并检查权限。\n", stderr)
        return 1
    }
}

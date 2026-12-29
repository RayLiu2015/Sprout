import Foundation

var failures = 0
func check(_ ok: @autoclosure () throws -> Bool, _ name: String, line: Int = #line) {
    let pass = (try? ok()) ?? false
    if !pass { failures += 1; print("✗ 第 \(line) 行 \(name)") }
}
func throwsUsage(_ work: () throws -> Void) -> Bool {
    do { try work(); return false } catch is Usage { return true } catch { return false }
}

func coreTests() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("sprout-test-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = DraftStore(root: root)
    try store.prepare()
    let zone = ISO8601DateFormatter()
    func at(_ s: String) -> Date { zone.date(from: s)! }
    let now = at("2026-12-24T12:00:00+08:00")
    func read(_ args: String...) throws -> Output { try readDrafts(store, args, now: now) }

    // 按日末版与跨日（北京时间）
    var work = Draft()
    work.created = at("2026-12-22T09:00:00+08:00")
    work.touch("第一天的内容", at: at("2026-12-22T23:59:00+08:00"))
    try store.save(work, body: "第一天的内容")
    work.touch("第二天的内容，改过了", at: at("2026-12-23T00:01:00+08:00"))
    try store.save(work, body: "第二天的内容，改过了")
    check(try read("read", "--date", "2026-12-22").items.first?.text == "第一天的内容", "取当日末版")
    check(try read("list", "--date", "2026-12-22").items.first?.title == "第一天的内容", "按日读取时规则标题来自当日正文")
    check(try read("read", "--date", "2026-12-23").items.first?.text == "第二天的内容，改过了", "跨日后取新版")
    check(try read("list", "--date", "2026-12-24").status == "empty", "没编辑的日期为空")
    check(try read("list", "--days", "2").items.count == 1, "最近两天")
    check(try read("list", "--days", "1").items.isEmpty, "只看今天")
    check(try read("list").items.first?.text == nil, "清单不带全文")

    // 私人草稿与切换
    var secret = Draft()
    secret.shared = false
    secret.touch("私人内容 蓝莓", at: now)
    try store.save(secret, body: "私人内容 蓝莓")
    check(try read("search", "蓝莓").items.isEmpty, "私人不可搜")
    check(try read("read", secret.shortID).items.isEmpty, "私人不可按编号取")
    check(try read("list", "--archived").items.count == 1, "私人不进清单")
    let previouslyShared = work
    work.shared = false
    work.days = [:]
    try store.save(work, body: nil)
    check(store.readableText(previouslyShared) == nil, "读取前转为私人时不能沿用旧清单的权限")
    check(try FileManager.default.contentsOfDirectory(atPath: store.history(work.id).path).isEmpty, "转私人清掉历史版本")
    work.shared = true
    try store.save(work, body: nil)
    check(try read("list", "--date", "2026-12-22").items.isEmpty, "转回后旧版本不复活")

    // 归档
    work.archived = true
    work.touch("归档前写的", at: now)
    try store.save(work, body: "归档前写的")
    check(try read("list").items.isEmpty, "默认不含归档")
    check(try read("list", "--days", "1").items.first?.archived == true, "按日期读取包含归档并标注")

    // 35 天保留
    var old = Draft()
    old.touch("a", at: at("2026-11-01T10:00:00+08:00"))
    try store.save(old, body: "a")
    old.touch("ab", at: now)
    try store.save(old, body: "ab")
    check(old.days.count == 1, "过期版本被清理")
    check(try FileManager.default.contentsOfDirectory(atPath: store.history(old.id).path) == ["2026-12-24.txt"], "过期文件被删除")

    // 大文本分段
    let big = (1...5000).map { "第\($0)行 数据" }.joined(separator: "\n")
    var long = Draft()
    long.touch(big, at: now)
    try store.save(long, body: big)
    var rebuilt = [String](), from = 1, rounds = 0
    while rounds < 100 {
        rounds += 1
        let item = try read("read", long.shortID, "--from", "\(from)", "--max-chars", "5000").items[0]
        rebuilt.append(item.text!)
        guard let next = item.nextLine else { break }
        from = next
    }
    check(rebuilt.joined(separator: "\n") == big, "分段读取可完整拼回")
    check(try read("read", "--days", "1").items.first { $0.id == long.shortID }!.text!.count <= 6000, "批量读取有上限")
    check(try read("search", "第4999行").items.first?.hits?.first?.line == 4999, "搜索给出行号")
    let one = String(repeating: "x", count: 9000)
    long.touch(one, at: now)
    try store.save(long, body: one)
    check(try read("read", long.shortID, "--max-chars", "100").items[0].nextLine == nil, "超长单行不会死循环")
    check(try read("read", long.shortID, "--max-chars", "100").status == "partial", "超长单行标记不完整")

    // 密钥
    // 动态生成测试串，不保留任何有效的凭据。
    let marker = "testSeed"
    let fake = marker + String(repeating: "q", count: 16)
    let pem = "-----BEGIN " + "RSA PRIVATE KEY-----" + "\nTEST-ONLY\nmock\n" + "-----END " + "RSA PRIVATE KEY-----"
    let leaks = ["password = " + fake, "\"accessToken\": \"" + fake + "\"", "Authorization: Bearer " + fake,
                 "密码：" + fake, "https://sample:" + fake + "@example.org/demo", "Cookie: demo=" + fake,
                 "sk-" + fake, pem]
    for (i, leak) in leaks.enumerated() { check(hasSecret(leak), "检测合成测试串 \(i)") }
    for fine in ["token 过期后怎么刷新", "密码登录流程梳理", "timeout: 5000", "https://example.org/guide/123"] {
        check(!hasSecret(fine), "不误判 \(fine)")
    }
    let masked = redact("a\n" + pem + "\nb").text
    check(!masked.contains("TEST-ONLY") && masked.split(separator: "\n", omittingEmptySubsequences: false).count == 6, "遮盖后行数不变")
    var leaky = Draft()
    leaky.touch(leaks[0], at: now)
    try store.save(leaky, body: leaks[0])
    let all = String(decoding: try JSONEncoder().encode(read("read", "--days", "1")), as: UTF8.self)
        + String(decoding: try JSONEncoder().encode(read("list")), as: UTF8.self)
        + String(decoding: try JSONEncoder().encode(read("search", "password")), as: UTF8.self)
    check(!all.contains(marker), "任何输出都不带密钥（含标题和预览）")
    let clipped = "今日清单备忘录 password=" + fake
    leaky.touch(clipped, at: now)
    try store.save(leaky, body: clipped)
    check(try read("read", leaky.shortID).items.first?.title.contains("test") == false, "截断后的自动标题也不显示部分字段值")

    // 元信息损坏：正文保留，按私人处理
    try Data("{oops".utf8).write(to: store.meta(old.id))
    let loaded = try store.load()
    check(loaded.recovered == 1 && loaded.drafts.first { $0.id == old.id }?.shared == false, "损坏的草稿按私人恢复")
    check(try read("list").status == "partial", "覆盖不完整时如实标注")

    // 参数
    for bad in [["list", "--date", "2026-12-25"], ["list", "--date", "2026-2-1"], ["read", "ab"], ["search"], ["nope"],
                ["list", "--days", "0"], ["list", "--days", "1", "--date", "2026-12-24"]] {
        check(throwsUsage { _ = try readDrafts(store, bad, now: now) }, "拒绝 \(bad.joined(separator: " "))")
    }

    // 大文本不能卡：超长单行、每行都像键值对
    func seconds(_ work: () -> Void) -> Double { let t = Date(); work(); return Date().timeIntervalSince(t) }
    let wall = String(repeating: "x", count: 1_500_000), pairs = (0..<50000).map { "\"key\($0)\": \"value \($0)\"," }.joined(separator: "\n")
    for (name, text) in [("超长单行", wall), ("五万行", pairs), ("超长 base64", String(repeating: "aGVsbG8+/", count: 160_000))] {
        let a = seconds { _ = redact(text) }, b = seconds { var d = Draft(); d.touch(text) }
        check(a < 2 && b < 2, "\(name) 处理过慢：密钥 \(a) 秒，统计 \(b) 秒")
    }

    // 类型与规则标题
    func title(_ s: String) -> String { ruleTitle(s, kind: Kind.detect(s)) }
    check(title(#"{"code":0,"data":{"retry":3},"msg":"ok"}"#) == "JSON · code、data、retry", "JSON 标题 " + title(#"{"code":0,"data":{"retry":3},"msg":"ok"}"#))
    check(title("帮我看下阳台番茄的种植计划\n1. 先准备花盆") == "阳台番茄的种植计划", "去客套")
    check(title("## 周三\n- [ ] 给番茄浇水") == "周三 · 给番茄浇水", "短首行补全")
    check(title("- (void)drawLeaf {\n    [self draw];\n    return;\n}") == "代码 · drawLeaf", "ObjC 标题")
    check(title("https://example.org/a\nhttps://example.org/b") == "2 个链接 · example.org", "链接标题")
    check(Kind.detect("[12:01:22.123] start\n12:01:23 draw\n12:01:25 finish") == .log, "日志识别")
    check(Kind.detect("明天要做：\n1. 画图\n2. 整理花盆") == .text, "普通文本")
    check(title("   \n\n") == "空白草稿", "空白")
    check(cleanTitle("标题：「春日花园」。\n解释…") == "春日花园", "清理模型输出")
    check(cleanTitle(String(repeating: "长", count: 40)) == nil, "拒绝过长输出")

    // Sublime 会话
    let session = root.appendingPathComponent("s.sublime_session")
    try Data(#"{"windows":[{"buffers":[{"contents":"草稿一"},{"file":"/a/b.m"},{"file":"/a/c.txt","contents":"没存的"},{"contents":"  "}]},{"buffers":[{"contents":"草稿二"}]}]}"#.utf8).write(to: session)
    check(try Sublime.read(session) == [.init(name: nil, text: "草稿一"), .init(name: "c.txt", text: "没存的"), .init(name: nil, text: "草稿二")], "解析 Sublime 会话")
}

import Foundation

struct SublimeDraft: Equatable {
    var name: String?      // 仅当它原本对应磁盘上的文件
    var text: String
}

/// 只读 Sublime 的会话文件，取还没存盘的内容。
enum Sublime {
    static var support: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sublime Text", isDirectory: true)
    }
    static var session: URL? {
        ["Local/Auto Save Session.sublime_session", "Local/Session.sublime_session"]
            .map { support.appendingPathComponent($0) }
            .compactMap { url in
                (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate).map { (url, $0) }
            }
            .max { $0.1 < $1.1 }?.0
    }
    static func read(_ url: URL) throws -> [SublimeDraft] {
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        var out = [SublimeDraft]()
        for window in object?["windows"] as? [[String: Any]] ?? [] {
            for buffer in window["buffers"] as? [[String: Any]] ?? [] {
                guard let text = buffer["contents"] as? String, !text.trimmed.isEmpty else { continue }
                let file = (buffer["file"] as? String).map { ($0 as NSString).lastPathComponent }
                out.append(SublimeDraft(name: file, text: text))
            }
        }
        return out
    }
}

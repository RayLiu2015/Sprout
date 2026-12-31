import Foundation

enum Indentation {
    static let unit = "    "
    typealias Edit = (range: NSRange, replacement: String, selection: NSRange)

    /// 将各行的前缀合成一次替换，选区和光标都按 AppKit 的 UTF-16 位置计算。
    static func edit(in text: NSString, selection: NSRange, removing: Bool) -> Edit? {
        let block = text.lineRange(for: selection)
        let prefix = removing ? "" : unit
        var start = selection.location, end = NSMaxRange(selection)
        var replacement = "", copied = block.location
        var line = block.location
        repeat {
            var next = 0, contentEnd = 0
            text.getLineStart(nil, end: &next, contentsEnd: &contentEnd, for: NSRange(location: line, length: 0))
            defer { line = next }
            // 多行之间的空行保持空白，但光标所在的空行也能开始缩进。
            if selection.length > 0 && line == contentEnd { continue }
            let removed = removing ? leadingWidth(in: text, at: line) : 0
            if removing && removed == 0 { continue }

            replacement += text.substring(with: NSRange(location: copied, length: line - copied))
            replacement += prefix
            copied = line + removed

            // 落在被删除的空格中的端点停在行首。
            func shift(_ position: Int) -> Int {
                position < line ? 0 : prefix.utf16.count - min(removed, position - line)
            }
            start += shift(selection.location)
            end += shift(NSMaxRange(selection))
        } while line < NSMaxRange(block)

        guard copied != block.location || !replacement.isEmpty else { return nil }
        let range = NSRange(location: block.location, length: copied - block.location)
        return (range, replacement, NSRange(location: start, length: end - start))
    }

    private static func leadingWidth(in text: NSString, at start: Int) -> Int {
        guard start < text.length else { return 0 }
        if text.character(at: start) == 0x09 { return 1 }
        var width = 0
        while width < unit.utf16.count && start + width < text.length && text.character(at: start + width) == 0x20 {
            width += 1
        }
        return width
    }
}

/// 只改空白，保留键的顺序、重复键和数字原文（JSONSerialization 重写会丢这些）。
func prettyJSON(_ text: String) -> String? {
    let input = Array(text.trimmed.utf8)
    guard let first = input.first, first == 0x7B || first == 0x5B,
          (try? JSONSerialization.jsonObject(with: Data(input))) != nil else { return nil }
    var out = [UInt8](), depth = 0, quoted = false, escaped = false, i = 0
    out.reserveCapacity(input.count * 2)
    func newline() { out.append(10); out.append(contentsOf: repeatElement(32, count: depth * 2)) }
    while i < input.count {
        let c = input[i]
        i += 1
        if quoted {
            out.append(c)
            if escaped { escaped = false } else if c == 0x5C { escaped = true } else if c == 0x22 { quoted = false }
            continue
        }
        switch c {
        case 0x22: quoted = true; out.append(c)
        case 0x20, 0x09, 0x0A, 0x0D: break
        case 0x7B, 0x5B:
            out.append(c)
            while i < input.count, [0x20, 0x09, 0x0A, 0x0D].contains(input[i]) { i += 1 }
            if i < input.count, input[i] == c + 2 { out.append(input[i]); i += 1 } else { depth += 1; newline() }
        case 0x7D, 0x5D: depth -= 1; newline(); out.append(c)
        case 0x2C: out.append(c); newline()
        case 0x3A: out.append(c); out.append(32)
        default: out.append(c)
        }
    }
    return String(decoding: out, as: UTF8.self)
}

enum Continuation: Equatable { case insert(String), clear }
/// 回车时续上缩进和列表符号。空列表项再回车就结束列表。
func continuation(of line: String) -> Continuation {
    let indent = String(line.prefix { $0 == " " || $0 == "\t" })
    let rest = line.dropFirst(indent.count)
    if let mark = rest.range(of: #"^([-*•+]( \[[ xX]\])?|\d{1,3}[.)、])\s*"#, options: .regularExpression) {
        let marker = String(rest[mark])
        // 「-」「1.」后面要有空格才算列表，「1、」不要求
        guard marker.last == " " || marker.contains("、") else { return .insert("\n" + indent) }
        if rest[mark.upperBound...].allSatisfy(\.isWhitespace) { return .clear }
        if let n = Int(marker.prefix { $0.isNumber }) {
            return .insert("\n" + indent + String(n + 1) + marker.drop { $0.isNumber })
        }
        return .insert("\n" + indent + marker.replacingOccurrences(of: #"\[[xX]\]"#, with: "[ ]", options: .regularExpression))
    }
    return .insert("\n" + indent)
}

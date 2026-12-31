import AppKit

/// 用实际窗口分发 Tab / Shift-Tab，覆盖输入法和系统按键绑定所在的入口。
@MainActor func indentationTests(_ text: DraftTextView, in window: NSWindow) {
    window.makeFirstResponder(text)
    func tab(back: Bool = false) {
        let key = back ? "\u{19}" : "\t"
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: back ? .shift : [],
                                     timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                     context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: 48)!
        window.sendEvent(event)
    }
    func place(_ body: String, _ location: Int, _ length: Int = 0) {
        text.string = body
        text.setSelectedRange(NSRange(location: location, length: length))
        text.undoManager?.removeAllActions()
    }
    func expect(_ body: String, _ location: Int, _ length: Int, _ name: String, line: Int = #line) {
        check(text.string == body && text.selectedRange() == NSRange(location: location, length: length) &&
              window.firstResponder === text, "\(name) \(text.string.debugDescription) \(text.selectedRange())", line: line)
    }

    place("", 0)
    tab()
    expect("    ", 4, 0, "空白稿可缩进")
    text.insertText("1. 浇水", replacementRange: text.selectedRange())
    text.insertNewline(nil)
    expect("    1. 浇水\n    2. ", 17, 0, "缩进列表回车续写")
    tab()
    expect("    1. 浇水\n        2. ", 21, 0, "空列表项整体缩进")
    tab(back: true)
    expect("    1. 浇水\n    2. ", 17, 0, "减少一级后仍可继续输入")
    text.insertText("施肥", replacementRange: text.selectedRange())
    expect("    1. 浇水\n    2. 施肥", 19, 0, "缩进后打字不覆盖已有内容")

    place("记录\n", 3)
    text.indent(nil)
    expect("记录\n    ", 7, 0, "菜单可缩进文末空行")
    text.outdent(nil)
    expect("记录\n", 3, 0, "菜单可恢复空行")
    place("种🌱子", 3)
    tab()
    expect("    种🌱子", 7, 0, "行中光标随原文字移动")
    tab(back: true)
    expect("种🌱子", 3, 0, "退回原位置")
    place("种🌱子", 1, 2)
    tab(back: true)
    expect("种🌱子", 1, 2, "没有缩进时保留选区")
    check(text.undoManager?.canUndo == false, "无改动不记撤销")
    tab()
    expect("    种🌱子", 5, 2, "单行局部选中不丢字")
    tab(back: true)
    expect("种🌱子", 1, 2, "单行减少缩进保留选区")

    let body = "甲乙\r\n\r\n丙\r\n丁"
    place(body, 1, 8)
    tab()
    expect("    甲乙\r\n\r\n    丙\r\n丁", 5, 12, "保留换行符和空行，选区止于下一行行首时不缩进该行")
    spin()
    text.undoManager?.undo()
    expect(body, 1, 8, "多行缩进一次撤销并恢复选区")
    text.undoManager?.redo()
    expect("    甲乙\r\n\r\n    丙\r\n丁", 5, 12, "多行缩进一次重做并恢复选区")
    place("\t甲\n  乙\n    丙", 0, 9)
    tab(back: true)
    expect("甲\n乙\n丙", 0, 4, "兼容制表符、短缩进和选区终点在空格中")
    place("    正文", 2)
    tab(back: true)
    expect("正文", 0, 0, "光标在移除的空格里时回到行首")

    place("小", 1)
    text.insertText("树", replacementRange: text.selectedRange())
    spin()
    tab()
    spin()
    text.insertText("苗", replacementRange: text.selectedRange())
    spin()
    text.undoManager?.undo()
    expect("    小树", 6, 0, "撤销后续输入时保留缩进")
    text.undoManager?.undo()
    expect("小树", 2, 0, "缩进与之前的输入分开撤销")
    text.undoManager?.undo()
    expect("小", 1, 0, "保留缩进前的撤销记录")

    place("写", 1)
    text.setMarkedText("zi", selectedRange: NSRange(location: 2, length: 0), replacementRange: text.selectedRange())
    text.indent(nil)
    text.outdent(nil)
    check(text.hasMarkedText() && text.string == "写zi", "拼音组词时缩进命令不改动候选文字")
    text.unmarkText()
}

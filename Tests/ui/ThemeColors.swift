import AppKit

@MainActor func testThemeColors(_ model: AppModel, panel: NSView, click: (CGFloat, CGFloat) -> Void,
                                shot: (String) throws -> Void) throws {
    let colors = [0xFFF0BD, 0xDCEDCF, 0xFFE2DE, 0xD8EEFF, 0xEAE0FF, 0x272745, 0xFFF9EF, 0xBCF1E9, 0xFFD5AA, 0x263334]
    check(PaperColor.presets.map(\.rgb) == colors, "便笺的十种纸色和顺序")
    for rgb in colors + [0, 1, 0xFFFFFF, 0x00FF00, 0x7F7F7F, 0x0AB143] {
        let sample = ColorSample(rgb)
        check(sample.rgb == rgb && ColorSample.parse(sample.hex) == rgb, "六位 HEX 往返 \(sample.hex)")
    }
    check(ColorSample.parse(" abcD09\n") == 0xABCD09, "可粘贴不带井号的六位色值")
    for bad in ["", "#", "123", "##ABCDEF", "FFGGFF", "-12345", "12 456", "00000000"] {
        check(ColorSample.parse(bad) == nil, "拒绝非法色值 \(bad)")
    }
    check(ColorSample(0xDBEBF0).palette(false).side == 0xDBEBF0, "浅色纸张保留准确色值")
    for theme in Theme.allCases {
        var prefs = Prefs()
        prefs.theme = theme
        prefs.themeColor = 0x5E64DA
        check(prefs.palette(false) == ColorSample(0x5E64DA).palette(false), "\(theme.name)可自定颜色")
        prefs.themeColor = theme.originalColor
        check(prefs.themeColors.isEmpty && prefs.palette(true) == theme.palette(true), "\(theme.name)恢复原色")
    }

    let settings = model.store.root.appendingPathComponent("settings.json")
    let text = model.pane!.text, initial = model.prefs, body = text.string, selection = text.selectedRange()
    defer { model.prefs = initial }
    click(83, 104) // 蓝猫
    model.prefs.look = .light
    spin()
    for (i, paper) in PaperColor.presets.enumerated() {
        click(CGFloat(83 + i * 28), 341)
        check(model.prefs.theme == .cat && model.prefs.themeColor == paper.rgb && text.palette == paper.light,
              "点选\(paper.name)后保留插画并更新正文")
    }
    click(279, 341) // 薄荷绿
    try capture(panel, name: "colors-mint")
    try shot("mint-cat")
    click(220, 104) // 荷塘
    check(model.prefs.themeColor == Theme.frog.originalColor, "蓝猫配色不影响荷塘")
    click(307, 341) // 杏橙
    click(83, 104)
    check(model.prefs.themeColor == 0xBCF1E9 && text.palette.side == 0xBCF1E9, "回到蓝猫记得薄荷绿")
    let before = try Data(contentsOf: settings)
    let size = panel.fittingSize
    click(374, 341) // 彩色圆环
    click(156, 302) // 色相
    click(157, 165) // 饱和度、明度
    check(panel.fittingSize == size, "进入取色器时面板大小不变")
    try capture(panel, name: "custom-color")
    let preview = try Data(contentsOf: settings)
    check(preview == before && text.palette.side == 0xBCF1E9, "取色时只预览")
    click(332, 80) // 取消
    check(model.prefs.themeColor == 0xBCF1E9, "取消保留之前的颜色")
    click(374, 341)
    click(156, 302)
    click(157, 165)
    click(392, 80) // 应用
    let picked = model.prefs.themeColor
    check(!colors.contains(picked) && (picked & 255) > picked >> 16 && text.palette == ColorSample(picked).palette(false),
          "取色器应用蓝色并更新正文")

    func hexField(_ view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        for child in view.subviews { if let field = hexField(child) { return field } }
        return nil
    }
    click(374, 341)
    guard let input = hexField(panel), panel.window?.makeFirstResponder(input) == true,
          let editor = input.currentEditor() as? NSTextView else {
        check(false, "可在自定主题色面板输入 HEX")
        return
    }
    func enter(_ hex: String) {
        editor.selectAll(nil)
        editor.insertText(hex, replacementRange: editor.selectedRange())
        spin()
    }
    check(editor.string == ColorSample(picked).hex, "重新取色时显示当前的 HEX")
    enter("#ABCXYZ")
    click(392, 80)
    check(model.prefs.themeColor == picked && hexField(panel) != nil, "非法 HEX 不能应用")
    enter("#5e64da")
    click(392, 80)
    check(model.prefs.themeColor == 0x5E64DA && text.palette == ColorSample(0x5E64DA).palette(false), "输入 HEX 后应用")
    model.prefs.look = .dark
    spin()
    check(text.palette == ColorSample(0x5E64DA).palette(true) && text.palette == model.palette, "自定色跟随深浅色外观")
    try shot("custom-cat-dark")
    let restored = Prefs.load(settings)
    check(restored?.themeColors == ["cat": 0x5E64DA, "frog": 0xFFD5AA] && restored?.palette(true) == text.palette,
          "从磁盘恢复各主题的颜色")
    click(407, 341)
    check(model.prefs.themeColors == ["frog": 0xFFD5AA] && text.palette == Theme.cat.palette(true),
          "恢复原色只清除当前主题的设置")
    check(text.string == body && text.selectedRange() == selection && !model.unsaved, "调色不改动草稿正文、选区或保存状态")
}

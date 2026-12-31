import AppKit

/// 每行一样高、基线一样齐。中文和英文用的是两套字体，默认行高差几点，
/// 用拼音打字时每上屏一个词，当前行就变一次高，下面的内容甚至整个滚动位置都会跟着跳。
final class EvenLayout: NSLayoutManager, NSLayoutManagerDelegate {
    private(set) var height: CGFloat = 20
    private(set) var baseline: CGFloat = 15
    private var textHeight: CGFloat = 20
    private var textTop: CGFloat = 0
    var textCenter: CGFloat { textTop + textHeight / 2 }

    func fit(_ font: NSFont, spacing: CGFloat) {
        let sample = "中"
        let han = CTFontCreateForString(font, sample as CFString, CFRange(location: 0, length: 1)) as NSFont
        baseline = ceil(max(font.ascender, han.ascender))
        height = baseline + ceil(max(-font.descender, -han.descender)) + spacing

        // 用固定字形的视觉中心对齐光标，空行、拼音和中英文混排时都不随内容跳动。
        var glyph = CGGlyph()
        let center = CTFontGetGlyphsForCharacters(han, Array(sample.utf16), &glyph, 1)
            ? han.boundingRect(forCGGlyph: glyph).midY : font.capHeight / 2
        textHeight = font.pointSize * 1.1
        textTop = baseline - center - textHeight / 2
    }

    // AppKit 以 usedRect 定位系统光标。整行仍包含行距，文字基线也不变。
    private func fitLine(_ rect: inout NSRect, used: inout NSRect) {
        rect.size.height = height
        used.origin.y = rect.minY + textTop
        used.size.height = textHeight
    }

    func layoutManager(_ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>, lineFragmentUsedRect used: UnsafeMutablePointer<NSRect>,
                       baselineOffset: UnsafeMutablePointer<CGFloat>, in container: NSTextContainer, forGlyphRange range: NSRange) -> Bool {
        fitLine(&rect.pointee, used: &used.pointee)
        baselineOffset.pointee = baseline
        return true
    }
    /// 文末的空行不经过上面的回调
    override func setExtraLineFragmentRect(_ rect: NSRect, usedRect: NSRect, textContainer: NSTextContainer) {
        var rect = rect, used = usedRect
        fitLine(&rect, used: &used)
        super.setExtraLineFragmentRect(rect, usedRect: used, textContainer: textContainer)
    }
}

final class DraftTextView: NSTextView {
    let even: EvenLayout
    private init(_ container: NSTextContainer, _ layout: EvenLayout) {
        even = layout
        super.init(frame: NSRect(x: 0, y: 0, width: 400, height: 300), textContainer: container)
    }
    required init?(coder: NSCoder) { fatalError() }
    var changed: (() -> Void)?
    var palette = Theme.field.palette(false)
    var kind = Kind.text
    private var pending = false
    private var highlightedLine = NSRect.zero

    static func make() -> DraftTextView {
        let storage = NSTextStorage(), layout = EvenLayout()
        let container = NSTextContainer(size: NSSize(width: 400, height: CGFloat.greatestFiniteMagnitude))
        layout.allowsNonContiguousLayout = true
        layout.delegate = layout
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        let view = DraftTextView(container, layout)
        view.isRichText = false
        view.allowsUndo = true
        view.usesFindBar = true
        view.isIncrementalSearchingEnabled = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.smartInsertDeleteEnabled = false
        view.textContainerInset = NSSize(width: 14, height: 18)
        view.isVerticallyResizable = true
        view.autoresizingMask = .width
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        return view
    }

    override func didChangeText() {
        super.didChangeText()
        changed?()
        scheduleHighlight()
    }

    // 当前行只铺一层很淡的底色，不改字符属性、选区或排版。
    private var currentLine: NSRect {
        let range = selectedRange()
        guard range.length == 0, range.location != NSNotFound else { return .zero }
        let count = source.length
        var row: NSRect
        if range.location == count && even.extraLineFragmentTextContainer != nil {
            row = even.extraLineFragmentRect
        } else {
            guard count > 0 else { return .zero }
            let at = min(count - 1, max(0, range.location - (selectionAffinity == .upstream ? 1 : 0)))
            row = even.lineFragmentRect(forGlyphAt: even.glyphIndexForCharacter(at: at), effectiveRange: nil,
                                        withoutAdditionalLayout: true)
        }
        let top = row.minY + even.textCenter - row.height / 2
        return NSRect(x: 0, y: textContainerOrigin.y + top.rounded(), width: bounds.width, height: row.height)
    }

    func refreshLine() {
        let line = currentLine
        guard line != highlightedLine else { return }
        setNeedsDisplay(highlightedLine)
        setNeedsDisplay(line)
        highlightedLine = line
    }
    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        let line = currentLine
        highlightedLine = line
        guard !line.isEmpty, line.intersects(rect) else { return }
        NSColor(palette.accent).withAlphaComponent(0.045).setFill()
        line.intersection(rect).fill()
    }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if source.length == 0, let font {
            let start = textContainerOrigin
            let x = start.x + (textContainer?.lineFragmentPadding ?? 0) + 3
            let y = start.y + even.baseline - ceil(font.ascender)
            ("写点什么…" as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [
                .font: font, .foregroundColor: NSColor(palette.dim).withAlphaComponent(0.68)
            ])
        }
    }

    // MARK: 编辑习惯
    private var source: NSString { string as NSString }
    override func insertNewline(_ sender: Any?) {
        let at = selectedRange()
        guard at.length == 0, !hasMarkedText() else { return super.insertNewline(sender) }
        let start = source.lineRange(for: NSRange(location: at.location, length: 0)).location
        let before = source.substring(with: NSRange(location: start, length: at.location - start))
        guard before.utf16.count < 2000 else { return super.insertNewline(sender) }
        switch continuation(of: before) {
        case .insert(let text): insertText(text, replacementRange: at)
        case .clear: insertText("", replacementRange: NSRange(location: start, length: at.location - start))
        }
    }
    private func lines(_ range: NSRange) -> NSRange { source.lineRange(for: range) }
    @discardableResult private func rewrite(_ range: NSRange, _ text: String, select: NSRange) -> Bool {
        guard shouldChangeText(in: range, replacementString: text) else { return false }
        textStorage?.replaceCharacters(in: range, with: NSAttributedString(string: text, attributes: typingAttributes))
        didChangeText()
        setSelectedRange(select)
        scrollRangeToVisible(select)
        return true
    }
    override func insertTab(_ sender: Any?) { indent(sender) }
    override func insertBacktab(_ sender: Any?) { outdent(sender) }
    override func indent(_ sender: Any?) { changeIndent(removing: false) }
    @objc func outdent(_ sender: Any?) { changeIndent(removing: true) }
    private func changeIndent(removing: Bool) {
        guard isEditable, !hasMarkedText(),
              let edit = Indentation.edit(in: source, selection: selectedRange(), removing: removing) else { return }
        breakUndoCoalescing()
        applyIndent(edit)
    }
    private func applyIndent(_ edit: Indentation.Edit) {
        // 系统撤销会选中被替换的前缀。将原选区和改动一起撤销，重做时也一样。
        let inverse: Indentation.Edit = (NSRange(location: edit.range.location, length: edit.replacement.utf16.count),
                                         source.substring(with: edit.range), selectedRange())
        let undo = undoManager
        undo?.disableUndoRegistration()
        let changed = rewrite(edit.range, edit.replacement, select: edit.selection)
        undo?.enableUndoRegistration()
        if changed {
            undo?.registerUndo(withTarget: self) { $0.applyIndent(inverse) }
        }
    }
    @objc func duplicateLine(_ sender: Any?) {
        let at = selectedRange(), range = lines(at)
        var text = source.substring(with: range)
        if !text.hasSuffix("\n") { text = "\n" + text }
        rewrite(NSRange(location: NSMaxRange(range), length: 0), text, select: NSRange(location: at.location + (text as NSString).length, length: at.length))
    }
    @objc func deleteLine(_ sender: Any?) {
        var range = lines(selectedRange())
        if range.location > 0, NSMaxRange(range) == source.length, !source.substring(with: range).hasSuffix("\n") {
            range = NSRange(location: range.location - 1, length: range.length + 1)
        }
        rewrite(range, "", select: NSRange(location: range.location, length: 0))
    }
    @objc func moveLineUp(_ sender: Any?) { shift(-1) }
    @objc func moveLineDown(_ sender: Any?) { shift(1) }
    private func shift(_ way: Int) {
        let at = selectedRange(), here = lines(at)
        if way < 0 ? here.location == 0 : NSMaxRange(here) >= source.length { return }
        let other = lines(NSRange(location: way < 0 ? here.location - 1 : NSMaxRange(here), length: 0))
        let whole = NSUnionRange(here, other)
        var top = source.substring(with: way < 0 ? here : other), bottom = source.substring(with: way < 0 ? other : here)
        if !top.hasSuffix("\n") { top += "\n"; bottom = String(bottom.dropLast()) }   // 最后一行没有换行符
        let offset = at.location - here.location
        let start = way < 0 ? whole.location : whole.location + (top as NSString).length
        rewrite(whole, top + bottom, select: NSRange(location: start + offset, length: min(at.length, whole.length - (start - whole.location) - offset)))
    }
    @discardableResult func formatJSON() -> Bool {
        let picked = selectedRange()
        let range = picked.length > 0 ? picked : NSRange(location: 0, length: source.length)
        guard let pretty = prettyJSON(source.substring(with: range)) else { return false }
        rewrite(range, pretty, select: NSRange(location: range.location, length: 0))
        return true
    }

    // MARK: 着色。只处理可见部分，大文件也不卡
    private static func rule(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: .anchorsMatchLines) }
    private static let url = rule(#"https?://[^\s"'<>（），。）]+"#)
    private static let grammar: [Kind: [(NSRegularExpression, KeyPath<Palette, Int>)]] = {
        let text: [(NSRegularExpression, KeyPath<Palette, Int>)] = [
            (rule(#"^#{1,6}\s.*$"#), \.accent), (rule(#"^\s*([-*•+]|\d{1,3}[.)、])(?=\s|[^\d\s.])"#), \.accent),
            (rule("`[^`\\n]+`"), \.mark), (url, \.accent), (rule(#"^\s*[-*] \[[xX]\].*$"#), \.dim), (rule(#"^\s*>.*$"#), \.dim)
        ]
        return [
            .text: text, .link: text,
            .json: [(rule(#"\b(true|false|null|-?\d+(\.\d+)?([eE][+-]?\d+)?)\b"#), \.mark), (rule(#""(\\.|[^"\\\n])*""#), \.ink),
                    (rule(#""(\\.|[^"\\\n])*"(?=\s*:)"#), \.accent)],
            .code: [(rule(#"(?<!\w)(@\w+|#\w+|if|else|for|while|return|switch|case|break|continue|func|def|class|struct|enum|let|var|const|import|from|static|void|self|nil|null|true|false|YES|NO|new|try|catch|public|private|async|await|function)\b"#), \.accent),
                    (rule(#"@?"(\\.|[^"\\\n])*""#), \.mark), (rule(#"(?<!:)//.*$|/\*[^\n]*?\*/|^\s*# .*$"#), \.dim)],
            .log: [(rule(#"^[\[\]\d\-/:.,TZ+ ]{8,}"#), \.dim), (rule(#"(?i)\b(error|fatal|fail(ed|ure)?|warn(ing)?|exception|timeout)\b"#), \.mark), (url, \.accent)]
        ]
    }()
    func scheduleHighlight() {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.async { [weak self] in self?.pending = false; self?.highlight() }
    }
    func highlight() {
        guard !hasMarkedText(), let layoutManager, let textContainer, source.length > 0 else { return }
        let shown = layoutManager.glyphRange(forBoundingRect: visibleRect.insetBy(dx: 0, dy: -200), in: textContainer)
        let seen = layoutManager.characterRange(forGlyphRange: shown, actualGlyphRange: nil)
        let wide = source.lineRange(for: seen)
        let start = max(wide.location, seen.location - 4000), end = min(NSMaxRange(wide), NSMaxRange(seen) + 4000)
        let range = NSRange(location: start, length: end - start)
        layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
        for (regex, color) in Self.grammar[kind] ?? [] {
            let tint = NSColor(palette[keyPath: color])
            regex.enumerateMatches(in: string, range: range) { match, _, _ in
                guard let match else { return }
                layoutManager.addTemporaryAttribute(.foregroundColor, value: tint, forCharacterRange: match.range)
            }
        }
    }
}

final class LineRuler: NSRulerView {
    private(set) var starts = [0]      // 每一行开头的字符位置
    private var text: DraftTextView { clientView as! DraftTextView }
    init(_ text: DraftTextView, _ scroll: NSScrollView) {
        super.init(scrollView: scroll, orientation: .verticalRuler)
        clientView = text
        clipsToBounds = true
        starts = [0] + Self.breaks(text.string as NSString, NSRange(location: 0, length: (text.string as NSString).length))
        refresh()
    }
    required init(coder: NSCoder) { fatalError() }
    override var isOpaque: Bool { false }

    static func breaks(_ s: NSString, _ range: NSRange) -> [Int] {
        var found = [Int](), at = range.location
        while at < NSMaxRange(range) {
            let next = s.range(of: "\n", options: .literal, range: NSRange(location: at, length: NSMaxRange(range) - at))
            if next.location == NSNotFound { break }
            at = next.location + 1
            found.append(at)
        }
        return found
    }
    /// 文字一改就更新，只重算改动的那一段，后面的行整体挪位。range 是改完后的范围
    func edited(_ s: NSString, _ range: NSRange, _ delta: Int) {
        func after(_ place: Int) -> Int {      // 第一个行首大于 place 的行
            var low = 0, high = starts.count
            while low < high { let mid = (low + high) / 2; if starts[mid] <= place { low = mid + 1 } else { high = mid } }
            return low
        }
        let first = after(range.location), last = after(NSMaxRange(range) - delta)
        if delta != 0 { for i in last..<starts.count { starts[i] += delta } }
        starts.replaceSubrange(first..<last, with: Self.breaks(s, range))
    }
    func refresh() {
        let digits = max(2, String(starts.count).count)
        let width = ceil(CGFloat(digits) * size * 0.64) + 26
        if abs(width - ruleThickness) > 0.5 { ruleThickness = width }
        needsDisplay = true
    }
    private var size: CGFloat { min(21, max(10, (text.font?.pointSize ?? 17) * 0.68)) }
    private(set) var painted = 0           // 上次画到第几行，测试用来确认屏幕真的跟上了
    override func draw(_ dirtyRect: NSRect) { drawHashMarksAndLabels(in: dirtyRect) }
    override func drawHashMarksAndLabels(in rect: NSRect) {
        NSColor(text.palette.page).setFill()
        bounds.fill()
        NSColor(text.palette.line).withAlphaComponent(0.7).setFill()
        NSRect(x: bounds.maxX - 1, y: bounds.minY, width: 1, height: bounds.height).fill()
        guard let box = text.textContainer else { return }
        let layout = text.even
        let origin = convert(NSPoint.zero, from: text).y + text.textContainerOrigin.y
        let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .regular)
        let current = text.selectedRange().location
        func label(_ line: Int, _ baseline: CGFloat, _ active: Bool) {
            let color = NSColor(active ? text.palette.accent : text.palette.dim).withAlphaComponent(active ? 1 : 0.88)
            let s = NSAttributedString(string: String(line), attributes: [.font: font, .foregroundColor: color])
            let center = baseline - layout.baseline + layout.textCenter
            s.draw(at: NSPoint(x: ruleThickness - 12 - s.size().width, y: center + font.capHeight / 2 - ceil(font.ascender)))
        }
        let length = (text.string as NSString).length
        let seen = layout.characterRange(forGlyphRange: layout.glyphRange(forBoundingRect: text.visibleRect, in: box), actualGlyphRange: nil)
        var low = 0, high = starts.count - 1      // 二分找第一个可见行
        while low < high { let mid = (low + high + 1) / 2; if starts[mid] <= seen.location { low = mid } else { high = mid - 1 } }
        var line = low
        while line < starts.count, starts[line] <= NSMaxRange(seen) {
            let at = starts[line]
            let active = current >= at && (line + 1 == starts.count || current < starts[line + 1])
            if at < length {
                let glyph = layout.glyphIndexForCharacter(at: at)
                let top = origin + layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY
                label(line + 1, top + layout.baseline, active)
            } else { label(line + 1, origin + layout.extraLineFragmentRect.minY + layout.baseline, active) }
            line += 1
        }
        painted = line
    }
}

/// 只让状态栏订阅光标变化。输入、选区移动时不重排整个草稿列表。
final class CursorPosition: ObservableObject {
    @Published private(set) var line = 1
    @Published private(set) var column: Int? = 1

    func update(_ text: NSString, location: Int, starts: [Int]) {
        guard location <= text.length, !starts.isEmpty else { return }
        var low = 0, high = starts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if starts[mid] <= location { low = mid } else { high = mid - 1 }
        }
        let prefix = NSRange(location: starts[low], length: location - starts[low])
        // 超长单行仅显示行号，避免每次按键都从行首扫描数十万字符。
        let col = prefix.length > 8192 ? nil : text.substring(with: prefix).count + 1
        if line != low + 1 { line = low + 1 }
        if column != col { column = col }
    }
}

/// 一篇草稿一个编辑区，切换后撤销记录、光标和滚动位置都还在。
final class Pane: NSObject, NSTextViewDelegate, NSTextStorageDelegate {
    let id: UUID
    let scroll = NSScrollView()
    let text = DraftTextView.make()
    let position = CursorPosition()
    private(set) var ruler: LineRuler!
    private let undo = UndoManager()
    private var wrap: Bool?

    init(_ id: UUID, body: String, kind: Kind) {
        self.id = id
        super.init()
        text.string = body
        text.setSelectedRange(NSRange(location: 0, length: 0))
        text.kind = kind
        text.delegate = self
        scroll.documentView = text
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.borderType = .noBorder
        scroll.contentView.postsBoundsChangedNotifications = true
        ruler = LineRuler(text, scroll)
        text.textStorage?.delegate = self
        scroll.verticalRulerView = ruler
        scroll.hasVerticalRuler = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
    }
    @objc private func scrolled() { text.scheduleHighlight(); ruler.needsDisplay = true }
    func undoManager(for view: NSTextView) -> UndoManager? { undo }
    private func updatePosition() {
        guard let ruler else { return }
        position.update(text.string as NSString, location: text.selectedRange().location, starts: ruler.starts)
        text.refreshLine()
        ruler.needsDisplay = true
    }
    func textViewDidChangeSelection(_ notification: Notification) { updatePosition() }
    func textStorage(_ storage: NSTextStorage, didProcessEditing mask: NSTextStorageEditActions, range: NSRange, changeInLength delta: Int) {
        if mask.contains(.editedCharacters) { ruler.edited(storage.mutableString, range, delta) }
    }
    func textDidChange(_ notification: Notification) { ruler.refresh(); updatePosition() }

    func style(_ prefs: Prefs, _ dark: Bool) {
        let palette = prefs.palette(dark), font = prefs.face.font(prefs.fontSize)
        let spacing = NSMutableParagraphStyle()
        text.even.fit(font, spacing: (prefs.fontSize * 0.36).rounded())
        spacing.defaultTabInterval = (Indentation.unit as NSString).size(withAttributes: [.font: font]).width
        spacing.tabStops = []
        let look: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(palette.ink), .paragraphStyle: spacing]
        text.palette = palette
        text.defaultParagraphStyle = spacing
        text.font = font
        text.typingAttributes = look
        if let storage = text.textStorage {
            storage.beginEditing()
            storage.setAttributes(look, range: NSRange(location: 0, length: storage.length))
            storage.endEditing()
        }
        text.backgroundColor = NSColor(palette.page)
        scroll.backgroundColor = NSColor(palette.page)
        text.insertionPointColor = NSColor(palette.accent)
        text.selectedTextAttributes = [.backgroundColor: NSColor(palette.row)]
        if wrap != prefs.wrap {
            wrap = prefs.wrap
            text.isHorizontallyResizable = !prefs.wrap
            scroll.hasHorizontalScroller = !prefs.wrap
            text.textContainer?.widthTracksTextView = prefs.wrap
            let width = prefs.wrap ? max(100, scroll.contentSize.width) : CGFloat.greatestFiniteMagnitude
            text.textContainer?.size = NSSize(width: width, height: .greatestFiniteMagnitude)
            if prefs.wrap { text.setFrameSize(NSSize(width: width, height: text.frame.height)) }
            text.sizeToFit()
        }
        scroll.rulersVisible = prefs.numbers
        ruler.refresh()
        text.needsDisplay = true
        text.scheduleHighlight()
    }
}

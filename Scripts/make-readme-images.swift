import AppKit

let args = CommandLine.arguments
let source = URL(fileURLWithPath: args.count > 1 ? args[1] : "/tmp/allinoneime-selftest")
let output = URL(fileURLWithPath: args.count > 2 ? args[2] : "docs")
let language = args.count > 3 ? args[3] : "zh"
guard ["zh", "en"].contains(language) else {
    FileHandle.standardError.write(Data("unknown language '\(language)': zh or en\n".utf8))
    exit(2)
}
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func tr(_ chinese: String, _ english: String) -> String { language == "en" ? english : chinese }

func render(_ name: String) -> URL {
    source.appendingPathComponent(name + (language == "en" ? "-en" : "") + ".png")
}

func load(_ name: String) -> NSBitmapImageRep { load(url: render(name)) }

func rendered(_ name: String) -> Bool { FileManager.default.fileExists(atPath: render(name).path) }

func loadScene(_ name: String) -> NSBitmapImageRep { load(url: source.appendingPathComponent(name + ".png")) }

func marked(_ name: String, _ fallback: String) -> String {
    (try? String(contentsOf: source.appendingPathComponent(name + ".marked.txt"), encoding: .utf8)).flatMap { $0.isEmpty ? nil : $0 } ?? fallback
}

func load(url: URL) -> NSBitmapImageRep {
    guard let data = try? Data(contentsOf: url), let rep = NSBitmapImageRep(data: data) else {
        fatalError("missing \(url.path); run `make selftest` first")
    }
    return rep
}

func png(_ size: NSSize, scale: CGFloat, _ draw: () -> Void) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

struct Step {
    let caption: String
    let marked: String
    let panel: NSBitmapImageRep
    var selected = false
}

func cut(_ line: String, _ length: Int = 60) -> String { line.count > length ? String(line.prefix(length)) + "…" : line }

func composite(_ steps: [Step], columns: Int = .max, to name: String) throws {
    let scale: CGFloat = 2
    let margin: CGFloat = 28, gap: CGFloat = 36, captionHeight: CGFloat = 30, fieldHeight: CGFloat = 40
    let captionFont = NSFont.systemFont(ofSize: 15, weight: .semibold)
    let fieldFont = NSFont.systemFont(ofSize: 17)
    let panelSizes = steps.map { NSSize(width: CGFloat($0.panel.pixelsWide) / scale, height: CGFloat($0.panel.pixelsHigh) / scale) }
    let widths = zip(steps, panelSizes).map { step, size in
        max(size.width,
            (step.caption as NSString).size(withAttributes: [.font: captionFont]).width,
            (step.marked as NSString).size(withAttributes: [.font: fieldFont]).width + 30)
    }
    let columns = min(columns, steps.count)
    let rows = stride(from: 0, to: steps.count, by: columns).map { Array($0..<min($0 + columns, steps.count)) }
    let rowWidths = rows.map { row in row.map { widths[$0] }.reduce(0, +) + gap * CGFloat(row.count - 1) }
    let rowHeights = rows.map { row in captionHeight + fieldHeight + 6 + (row.map { panelSizes[$0].height }.max() ?? 0) }
    let width = margin * 2 + (rowWidths.max() ?? 0)
    let height = margin * 2 + rowHeights.reduce(0, +) + gap * CGFloat(rows.count - 1)

    let image = png(NSSize(width: width, height: height), scale: scale) {
        NSColor(calibratedWhite: 0.955, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        for (row, indices) in rows.enumerated() {
            var x = margin + ((rowWidths.max() ?? 0) - rowWidths[row]) / 2
            let top = height - margin - rowHeights.prefix(row).reduce(0, +) - gap * CGFloat(row)
            for index in indices {
                let step = steps[index], size = panelSizes[index]
                NSAttributedString(string: step.caption, attributes: [
                    .font: captionFont, .foregroundColor: NSColor(white: 0.15, alpha: 1),
                ]).draw(at: NSPoint(x: x, y: top - 20))
                let field = NSRect(x: x, y: top - captionHeight - fieldHeight, width: widths[index], height: fieldHeight)
                NSColor.white.setFill()
                NSBezierPath(roundedRect: field, xRadius: 8, yRadius: 8).fill()
                NSColor(white: 0.82, alpha: 1).setStroke()
                NSBezierPath(roundedRect: field.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8).stroke()
                let markedWidth = (step.marked as NSString).size(withAttributes: [.font: fieldFont]).width
                if step.selected {
                    NSColor(calibratedRed: 0.70, green: 0.84, blue: 1, alpha: 1).setFill()
                    NSRect(x: field.minX + 11, y: field.minY + 8, width: markedWidth + 2, height: 23).fill()
                }
                NSAttributedString(string: step.marked, attributes: [
                    .font: fieldFont, .foregroundColor: NSColor.black,
                    .underlineStyle: step.selected ? 0 : NSUnderlineStyle.single.rawValue,
                ]).draw(at: NSPoint(x: field.minX + 12, y: field.minY + 9))
                if !step.selected {
                    NSColor.controlAccentColor.setFill()
                    NSRect(x: field.minX + 12 + markedWidth + 2, y: field.minY + 9, width: 2, height: 21).fill()
                }
                step.panel.draw(in: NSRect(x: x, y: field.minY - 6 - size.height, width: size.width, height: size.height),
                                from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                x += widths[index] + gap
            }
        }
    }
    try image.write(to: output.appendingPathComponent(name))
}

if language == "en" {
    try composite([
        Step(caption: "① Type @translate and a sentence", marked: "translate › running 10 minutes late, start without me",
             panel: loadScene("en-translate-draft")),
        Step(caption: "② Press ⏎: a line in each language you added", marked: "translate › running 10 minutes late, start without me",
             panel: loadScene("en-translate")),
    ], to: "demo.png")
    try composite([
        Step(caption: "① Type @improve and a rough sentence", marked: "improve › this is a blocker bug your team need fix it asap",
             panel: loadScene("en-improve-draft")),
        Step(caption: "② Press ⏎: polished versions, plus rewrites", marked: "improve › this is a blocker bug your team need fix it asap",
             panel: loadScene("en-improve")),
    ], to: "improve.png")
    if rendered("8-voice-english") {
        try composite([
            Step(caption: "Type @improve, then hold right ⌥ to talk", marked: marked("8-voice-english", "improve › This is a blocker"),
                 panel: load("8-voice-english")),
        ], to: "voice.png")
    }
    try composite([
        Step(caption: "① Type @ first: the command list; letters filter it", marked: "@", panel: loadScene("en-palette")),
        Step(caption: "② @question and a question, press ⏎: the answer", marked: "question › what is quantum computing",
             panel: loadScene("en-question")),
    ], to: "commands.png")
} else {
    try composite([
        Step(caption: tr("① 开头打 @translate，再打拼音", "① Type @translate, then pinyin"),
             marked: "translate › wo jin tian you dian bu shu fu", panel: load("2-translate-pinyin")),
        Step(caption: tr("② 按 ⏎：三种地道的英文说法", "② Press ⏎: three idiomatic English versions"),
             marked: "translate › 我今天有点不舒服", panel: load("3-translate")),
    ], to: "demo.png")

    try composite([
        Step(caption: tr("① 开头打 @improve，再打拼音", "① Type @improve, then pinyin"),
             marked: "improve › wo jin tian you dian bu shu fu", panel: load("1b-sentence-pinyin")),
        Step(caption: tr("② 按 ⏎：润色 + 改写，不翻译", "② Press ⏎: polished, plus rewrites (no translation)"),
             marked: "improve › 我今天有点不舒服", panel: load("4-final-light")),
    ], to: "improve.png")

    try composite([
        Step(caption: tr("@improve 加英文：英文润色（含黑话）", "@improve with English: English polish (incl. Jargon)"),
             marked: "improve › this is a blocker bug your team need fix it asap", panel: load("7-english-light")),
        Step(caption: tr("@improve 加中文：中文润色 + 改写", "@improve with Chinese: Chinese polish + rewrites"),
             marked: "improve › 这个项目的进度太慢了", panel: load("7b-chinese-output")),
    ], to: "english.png")

    if rendered("8-voice") {
        try composite([
            Step(caption: tr("先打 @improve，再按住右 ⌥ 说话", "Type @improve, then hold right ⌥ to talk"),
                 marked: "improve › 我今天有", panel: load("8-voice")),
        ], to: "voice.png")
    }

    try composite([
        Step(caption: tr("① 开头打 @：命令列表，打字母筛选", "① Type @ first: the command list; letters filter it"),
             marked: "@", panel: load("10-palette")),
        Step(caption: tr("② @question 加问题，按 ⏎：回答", "② @question and a question, press ⏎: the answer"),
             marked: "question › 什么是量子计算", panel: load("11-question")),
    ], to: "commands.png")
}

try composite([
    Step(caption: tr("① @open 加名字：边打边找", "① @open and a name: results as you type"),
         marked: "open › calculator", panel: load("12-open")),
    Step(caption: tr("② 以 / 开头是路径：列出文件夹，Tab 补全", "② A path (starts with /): lists the folder, Tab completes"),
         marked: "open › /System/Applications/", panel: load("12b-open-path")),
], to: "open.png")

try composite([
    Step(caption: tr("打拼音：候选词横排，← → 选，↓ 展开五行", "Type pinyin: candidates side by side, ← → choose, ↓ opens five rows"),
         marked: marked("1b-pinyin-horizontal", "ni hao"), panel: load("1b-pinyin-horizontal")),
], to: "candidates-horizontal.png")
try composite([
    Step(caption: tr("① 结果出来后，直接打要怎么改", "① With the results up, type what to change"),
         marked: cut(marked("refine-typing", "improve › i wanted to let you know")), panel: load("refine-typing")),
    Step(caption: tr("② 按 ⏎：同一个面板里换成改过的结果", "② Press ⏎: the refined results, in the same panel"),
         marked: cut(marked("refine", "improve › i wanted to let you know")), panel: load("refine")),
], to: "refine.png")
try composite([
    Step(caption: tr("只打 @question：最近问过的问题，选一个直接看答案", "Type @question alone: your recent questions; pick one to see its answer"),
         marked: "question › ", panel: load("question-recent-list")),
], to: "recent-questions.png")
let selectedText = "pls tell bob.tester@example.com the meeting moved, or call 555-123-4567 tomorow"
try composite([
    Step(caption: tr("选中文字，打 @improve 按 ⏎：改写选中的文字，邮箱和电话不发给 AI",
                     "Select text, type @improve, ⏎: rewrites of the selection; the email and number never reach the AI"),
         marked: cut(selectedText, 90), panel: load("redaction"), selected: true),
], to: "selection.png")

try composite([
    Step(caption: tr("答案下面接着打下一个问题：⏎ 追问，⇧⏎ 上屏选中的答案",
                     "Type the next question under the answer: ⏎ asks it, ⇧⏎ inserts the answer selected"),
         marked: marked("question-chat", "question › what is rust"), panel: load("question-chat")),
], to: "question-chat.png")
try composite([
    Step(caption: tr("聊满后：⌘1、⌘2… 在装了的 agent、Claude 或 ChatGPT 里接着聊",
                     "After the last round: ⌘1, ⌘2 … go on in the agents installed, Claude or ChatGPT"),
         marked: marked("question-chat-handoff", "question › what is rust"), panel: load("question-chat-handoff")),
], to: "question-chat-handoff.png")

func releaseMarked(_ name: String, _ fallback: String) -> String { marked(name + (language == "en" ? "-en" : ""), fallback) }
try composite([
    Step(caption: tr("单独按住 Shift 1 秒：边打边译。打的字先成草稿，⏎ 直接上屏译文",
                     "Hold Shift for 1 s: Translate as You Type. Type a draft; ⏎ puts in the translation"),
         marked: releaseMarked("release-translate-mode", ""), panel: load("release-translate-mode")),
], to: "translate-as-you-type.png")
try composite([
    Step(caption: tr("① @reply 后按 ⌃V 贴上截图：在本机识别", "① @reply, then ⌃V a screenshot: read on this Mac"),
         marked: releaseMarked("release-reply-screenshot", "reply › "), panel: load("release-reply-screenshot")),
    Step(caption: tr("② 按 ⏎：三条回复，用对方的语言", "② Press ⏎: three replies, in their language"),
         marked: releaseMarked("release-reply", "reply › "), panel: load("release-reply")),
], to: "reply-screenshot.png")
try composite([
    Step(caption: tr("在 Chrome 里 @agent 加问题按 ⏎：网页也交给 agent", "@agent and a question in Chrome, ⏎: the page goes along"),
         marked: "", panel: load("release-agent-page")),
], to: "agent-page.png")

let oneAt = language == "en" ? "en-oneat-" : "oneat-"
try composite([
    Step(caption: tr("@ 加算式：⏎ 填入结果", "@ and a sum: ⏎ puts in its value"),
         marked: marked(oneAt + "sum", "@3*7+2"), panel: loadScene(oneAt + "sum")),
    Step(caption: tr("@ 加 App 名的拼音首字母：⏎ 打开它", "@ and the start of an app's name: ⏎ opens it"),
         marked: marked(oneAt + "app", tr("@xtsz", "@cal")), panel: loadScene(oneAt + "app")),
    Step(caption: tr("@ 加带时间的一句话：⏎ 加提醒", "@ and a time: ⏎ adds the reminder"),
         marked: marked(oneAt + "reminder", tr("@mingtianxiawusandiankaihui", "@call Bob tomorrow at 3pm")),
         panel: loadScene(oneAt + "reminder")),
    Step(caption: tr("@ 加问题：⏎ 问 AI", "@ and a question: ⏎ asks the AI"),
         marked: marked(oneAt + "question", tr("@weishenmetiankongshilansede", "@why is the sky blue?")),
         panel: loadScene(oneAt + "question")),
], columns: 2, to: "one-at.png")

let dark = language == "en" ? source.appendingPathComponent("en-improve-dark.png") : render("4-final-dark")
for (from, to) in [(dark, "panel-dark.png"), (render("6-settings"), "settings.png"), (render("14-dashboard"), "dashboard.png"),
                   (render("assistant"), "settings-search.png"), (render("settings-problem"), "settings-problem.png"),
                   (render("release-snippet-editor"), "snippet-editor.png")] {
    try? FileManager.default.removeItem(at: output.appendingPathComponent(to))
    try FileManager.default.copyItem(at: from, to: output.appendingPathComponent(to))
}
print("wrote \(output.path)/demo.png, improve.png, english.png, voice.png, commands.png, open.png, panel-dark.png, settings.png, dashboard.png, "
      + "candidates-horizontal.png, refine.png, recent-questions.png, selection.png, question-chat.png, question-chat-handoff.png, "
      + "settings-search.png, settings-problem.png, translate-as-you-type.png, reply-screenshot.png, agent-page.png, snippet-editor.png, "
      + "one-at.png")

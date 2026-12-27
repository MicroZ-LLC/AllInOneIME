import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import QuartzCore

@MainActor
final class ImagePreview {
    static let shared = ImagePreview()

    var keptImage: @MainActor (String) -> (image: ClipboardHistoryImage, file: URL)? = { ClipboardHistoryShared.keptImage(thumbnail: $0) }

    let window = ImagePreviewWindow()
    var view: ImagePreviewView { window.preview }
    let images = ImagePreviewImages()
    private(set) weak var panel: CandidatePanel?
    var shown: (layout: ImagePreviewLayout.Shown, file: URL)?
    var textShown: (row: Int, frame: CGRect)?
    private var updating = false
    private var told: String?
    private var screenEvents: ScreenEvents?

    func attach(to panel: CandidatePanel) {
        guard self.panel !== panel else { return }
        self.panel = panel
        window.level = panel.level
        panel.onPresent = { [weak self] in self?.update() }
        panel.onReplace = { [weak self] fresh in self?.attach(to: fresh) }
        panel.view.onHover = { [weak self] _ in self?.update() }
        if screenEvents == nil { screenEvents = ScreenEvents { [weak self] in self?.resurface() } }
    }

    private func resurface() {
        guard shown != nil || textShown != nil, panel?.isShowing == true else { return }
        CandidatePanel.unhideAppIfHidden()
        window.orderFrontRegardless()
    }

    func update() {
        guard let panel, panel.isShowing else { return hide() }
        let model = panel.view.model
        guard
            shown != nil || textShown != nil
                || model.rows.indices.contains(where: { Self.thumbnail(of: model, $0) != nil || model.rows[$0].fullText != nil })
        else { return }
        guard !updating else { return }
        updating = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.updating = false
                self.apply()
            }
        }
    }

    func apply() {
        guard let panel, panel.isShowing, let screen = panel.screen ?? NSScreen.main else { return hide() }
        let model = panel.view.model
        let pointer = NSEvent.mouseLocation
        let hovered = panel.view.hovered.flatMap { index in rowFrame(index, in: panel).map { $0.contains(pointer) } == true ? index : nil }
        var texts: [Int: String] = [:]
        let index = ImagePreviewLayout.row(hovered: hovered, chosen: model.highlighted) { index in
            if Self.thumbnail(of: model, index) != nil { return true }
            texts[index] = Self.previewedText(of: panel.view, index)
            return texts[index] != nil
        }
        if let index, let text = texts[index] { return applyText(text, row: index, panel: panel, screen: screen) }
        let state = ImagePreviewLayout.Panel(
            frame: panel.frame, hovered: index, chosen: nil, visible: screen.visibleFrame,
            scale: screen.backingScaleFactor)
        var files: [Int: (file: URL, thumbnail: String)] = [:]
        let next = ImagePreviewLayout.shown(state, inset: CandidateView.Metrics.padding) { index in
            guard let path = Self.thumbnail(of: model, index), let kept = keptImage(path), let row = rowFrame(index, in: panel) else {
                return nil
            }
            files[index] = (kept.file, path)
            return ImagePreviewLayout.ImageRow(pixels: CGSize(width: kept.image.width, height: kept.image.height), top: row.maxY)
        }
        guard let next, let found = files[next.row] else {
            tell(
                index.map {
                    "row \($0 + 1) of \(model.rows.count): \(files[$0] == nil ? "no kept image found" : "no room beside the panel")"
                })
            return hide()
        }
        let (file, thumbnail) = found
        let appearing = shown == nil && textShown == nil
        (shown, textShown) = ((next, file), nil)
        let side = max(next.imageSize.width, next.imageSize.height) * screen.backingScaleFactor
        let key = ImagePreviewImages.Key(file: file, pixels: Int(side.rounded(.up)))
        tell(
            "row \(next.row + 1) of \(model.rows.count): kept image found, on the panel's "
                + "\(next.frame.minX >= panel.frame.maxX ? "right" : "left") at \(Int(next.imageSize.width)) × \(Int(next.imageSize.height)) pt"
        )
        if view.decoded != key {
            let asked = CACurrentMediaTime()
            let decoded: @MainActor @Sendable (CGImage) -> Void = { [weak self] image in
                let took = Int((CACurrentMediaTime() - asked) * 1000)
                log.notice("image preview: decoded at \(key.pixels, privacy: .public) px in \(took, privacy: .public) ms")
                guard let self, self.shown?.file == key.file else { return }
                self.view.show(image, for: key)
            }
            if let image = images.image(key, done: decoded) {
                view.show(image, for: key)
            } else {
                view.show(thumbnail: CommandIcons.image(thumbnail))
            }
        }
        place(next.frame, beside: panel, appearing: appearing)
    }

    func place(_ frame: CGRect, beside panel: CandidatePanel, appearing: Bool) {
        window.appearance = panel.appearance
        window.alphaValue = panel.alphaValue
        if window.frame != frame {
            window.setFrame(frame, display: true)
            window.invalidateShadow()
        }
        if appearing { CandidatePanel.unhideAppIfHidden() }
        if !window.isVisible { window.orderFrontRegardless() }
        if appearing, window.alphaValue > 0 { animateAppearance(onTheRight: frame.minX >= panel.frame.maxX) }
    }

    func hide() {
        if panel?.isShowing != true {
            images.clear()
            Self.made = nil
            told = nil
        }
        guard shown != nil || textShown != nil else { return }
        (shown, textShown) = (nil, nil)
        window.contentView?.layer?.removeAnimation(forKey: "appear")
        window.alphaValue = 0
        view.clear()
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.shown == nil, self.textShown == nil else { return }
                self.window.orderOut(nil)
            }
        }
    }

    func tell(_ line: String?) {
        guard line != told else { return }
        told = line
        if let line { log.notice("image preview: \(line, privacy: .public)") }
    }

    static func thumbnail(of model: PanelModel, _ index: Int) -> String? {
        guard model.rows.indices.contains(index), case let .image(path, _)? = model.rows[index].icon?.glyph else { return nil }
        return path
    }

    func rowFrame(_ index: Int, in panel: CandidatePanel) -> NSRect? {
        guard let frame = panel.view.rowFrame(index) else { return nil }
        return panel.convertToScreen(panel.view.convert(frame, to: nil))
    }

    private func animateAppearance(onTheRight: Bool) {
        guard !CandidateView.reducesMotion, let layer = window.contentView?.layer else { return }
        let size = layer.bounds.size
        let pivot = CGPoint(x: onTheRight ? 0 : size.width, y: layer.contentsAreFlipped() ? 0 : size.height)
        let d = CGPoint(x: pivot.x - layer.anchorPoint.x * size.width, y: pivot.y - layer.anchorPoint.y * size.height)
        let grown = CATransform3DTranslate(CATransform3DScale(CATransform3DMakeTranslation(d.x, d.y, 0), 0.98, 0.98, 1), -d.x, -d.y, 0)
        let scale = CABasicAnimation(keyPath: "transform")
        scale.fromValue = NSValue(caTransform3D: grown)
        scale.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = 0.12
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(group, forKey: "appear")
    }

    func snapshot(appearance name: NSAppearance.Name = .aqua) -> NSBitmapImageRep? {
        guard let panel, let shownFrame = shown?.layout.frame ?? textShown?.frame else { return nil }
        let margin: CGFloat = 24, scale: CGFloat = 2
        let area = panel.frame.union(shownFrame).insetBy(dx: -margin, dy: -margin)
        let parts = [(panel.view as NSView, panel.frame), (view as NSView, shownFrame)].compactMap { part, frame in
            Self.render(part, appearance: NSAppearance(named: name)).map { ($0, frame.offsetBy(dx: -area.minX, dy: -area.minY)) }
        }
        guard
            let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(area.width * scale), pixelsHigh: Int(area.height * scale),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        rep.size = area.size
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        (name == .darkAqua ? NSColor(white: 0.12, alpha: 1) : NSColor(white: 0.93, alpha: 1)).setFill()
        NSRect(origin: .zero, size: area.size).fill()
        for (image, frame) in parts {
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
            shadow.shadowBlurRadius = 14
            shadow.shadowOffset = NSSize(width: 0, height: -4)
            shadow.set()
            image.draw(in: frame)
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    private static func render(_ view: NSView, appearance: NSAppearance?) -> NSImage? {
        let backgrounds = (view as? CandidateView)?.drawsBackground ?? (view as? ImagePreviewView)?.drawsBackground
        func drawsBackground(_ on: Bool) {
            (view as? CandidateView)?.drawsBackground = on
            (view as? ImagePreviewView)?.drawsBackground = on
        }
        view.appearance = appearance
        drawsBackground(true)
        defer {
            view.appearance = nil
            drawsBackground(backgrounds ?? false)
        }
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        let image = NSImage(size: view.bounds.size)
        image.addRepresentation(rep)
        return image
    }
}

final class ImagePreviewWindow: NSPanel {
    let preview = ImagePreviewView()

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 120), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        ignoresMouseEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        preview.drawsBackground = false
        contentView = CandidatePanel.glass(around: preview)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class ImagePreviewView: NSView {
    private(set) var image: NSImage?
    private(set) var decoded: ImagePreviewImages.Key?
    var text: TextShown?
    var drawsBackground = true

    func show(_ image: CGImage, for key: ImagePreviewImages.Key) {
        (self.image, text) = (NSImage(cgImage: image, size: .zero), nil)
        decoded = key
        needsDisplay = true
    }

    func show(thumbnail: NSImage?) {
        (image, decoded, text) = (thumbnail, nil, nil)
        needsDisplay = true
    }

    func show(text: TextShown) {
        guard self.text != text || image != nil else { return }
        (image, decoded, self.text) = (nil, nil, text)
        needsDisplay = true
    }

    func clear() {
        (image, decoded, text) = (nil, nil, nil)
        needsDisplay = true
    }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let radius = CandidateView.Metrics.cornerRadius
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.25, dy: 0.25), xRadius: radius - 0.25, yRadius: radius - 0.25)
        CandidateView.fillGround(shape, solid: drawsBackground, dark: dark)
        if let image {
            let frame = bounds.insetBy(dx: CandidateView.Metrics.padding, dy: CandidateView.Metrics.padding)
            let corners = NSBezierPath(
                roundedRect: frame, xRadius: CandidateView.Metrics.rowRadius, yRadius: CandidateView.Metrics.rowRadius)
            NSGraphicsContext.saveGraphicsState()
            corners.addClip()
            NSGraphicsContext.current?.imageInterpolation = .high
            image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
            NSColor.labelColor.withAlphaComponent(dark ? 0.16 : 0.1).setStroke()
            corners.lineWidth = 0.5
            corners.stroke()
        } else if let text {
            drawText(text)
        }
        (dark ? NSColor.white.withAlphaComponent(0.14) : NSColor.black.withAlphaComponent(0.1)).setStroke()
        shape.lineWidth = 0.5
        shape.stroke()
    }
}

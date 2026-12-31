import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

extension NSColor {
    static let suggestionGray = NSColor(PanelLight.suggestion)
}

struct OfferLabel {
    let text: String
    let lineHeight: CGFloat
    var kind = SessionOffer.Kind.reminder

    private static var ink: NSColor { .labelColor.withAlphaComponent(0.72) }
    private static let gap: CGFloat = 10
    private static let inset: CGFloat = 7
    private static let spacing: CGFloat = 5
    private static let shortestText: CGFloat = 150

    private var pointSize: CGFloat { min(max((lineHeight * 0.68).rounded(), 11), 14) }
    private var textFont: NSFont { .systemFont(ofSize: pointSize) }
    private var textAttributes: [NSAttributedString.Key: Any] { [.font: textFont, .foregroundColor: Self.ink] }
    private var keyAttributes: [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: max(pointSize * 0.75, 9), weight: .medium), .foregroundColor: Self.ink]
    }

    private var symbol: String {
        switch kind {
        case .reminder: "bell"
        case .chinese: "character.bubble"
        }
    }

    private var icon: NSImage? {
        NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: pointSize, weight: .regular).applying(.init(paletteColors: [Self.ink])))
    }

    private var textSize: NSSize { (text as NSString).size(withAttributes: textAttributes) }
    private var keySize: NSSize {
        let label = ("Tab" as NSString).size(withAttributes: keyAttributes)
        return NSSize(width: ceil(label.width) + 8, height: ceil(label.height) + 2)
    }

    var chrome: CGFloat { Self.gap + 2 * Self.inset + ceil(icon?.size.width ?? 0) + 2 * Self.spacing + keySize.width }
    var minimumTextWidth: CGFloat { min(ceil(textSize.width), Self.shortestText) }
    var size: NSSize { NSSize(width: ceil(textSize.width) + chrome, height: ceil(max(textSize.height, keySize.height)) + 6) }

    func draw(in bounds: NSRect) {
        let height = min(size.height, bounds.height)
        let chip = NSRect(x: bounds.minX + Self.gap, y: bounds.midY - height / 2, width: bounds.width - Self.gap, height: height)
        let shape = NSBezierPath(roundedRect: chip.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
        NSColor.controlBackgroundColor.setFill()
        shape.fill()
        NSColor.separatorColor.setStroke()
        shape.stroke()
        var x = chip.minX + Self.inset
        if let icon {
            icon.draw(in: NSRect(x: x, y: chip.midY - icon.size.height / 2, width: icon.size.width, height: icon.size.height))
            x += ceil(icon.size.width) + Self.spacing
        }
        let key = NSRect(x: chip.maxX - Self.inset - keySize.width, y: chip.midY - keySize.height / 2, width: keySize.width, height: keySize.height)
        NSAttributedString(string: text, attributes: textAttributes)
            .draw(with: NSRect(x: x, y: chip.midY - ceil(textSize.height) / 2, width: key.minX - Self.spacing - x, height: ceil(textSize.height)),
                  options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        drawKey(in: key)
    }

    private func drawKey(in key: NSRect) {
        NSColor.tertiaryLabelColor.setStroke()
        NSBezierPath(roundedRect: key.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3).stroke()
        let label = NSAttributedString(string: "Tab", attributes: keyAttributes), labelSize = label.size()
        label.draw(at: NSPoint(x: key.midX - labelSize.width / 2, y: key.midY - labelSize.height / 2))
    }
}

extension GhostOverlay {
    @discardableResult
    func show(_ offer: SessionOffer, at place: Place, field: NSRect? = nil) -> Bool {
        let label = OfferLabel(text: offer.text, lineHeight: place.line.height, kind: offer.kind)
        let caret = NSRect(x: place.x, y: place.line.minY, width: 0, height: place.line.height)
        let screen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: place.x, y: caret.midY)) } ?? NSScreen.main
        guard let frame = GhostPlacement.frame(size: label.size, caret: caret, visible: screen?.visibleFrame, field: field,
                                               chrome: label.chrome, minimumText: label.minimumTextWidth,
                                               below: offer.textFollows) else {
            hide()
            return false
        }
        ghost.text = offer.text
        ghost.offer = (offer, label)
        light.hide()
        present(in: frame)
        return true
    }
}

extension AllInOneIMEInputController {
    @MainActor
    func showOffer(_ offer: SessionOffer?, in client: IMKTextInput?) {
        ghostToken += 1
        guard let offer, let client else { return hideGhost() }
        let token = ghostToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            guard let self, token == self.ghostToken else { return }
            self.placeOffer(offer, in: client)
            guard token == self.ghostToken else { return }
            PanelAccessibility.announce(offer.text)
        }
    }

    @MainActor
    func placeOffer(_ offer: SessionOffer, in client: IMKTextInput) {
        let token = ghostToken
        let place = Self.ghostPlace(Self.caretRects(client), in: client.bundleIdentifier())
        guard token == ghostToken else { return }
        if let place {
            if ghostInPanel { hidePanelLine() }
            guard token == ghostToken else { return }
            if ghostField == nil { askGhostField(client) }
            GhostOverlay.shared.owner = self
            if GhostOverlay.shared.show(offer, at: place, field: ghostField ?? nil) { return }
        }
        placeGhostInPanel(offer.text, in: client)
    }
}

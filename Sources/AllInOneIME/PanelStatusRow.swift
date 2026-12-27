import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

struct StatusRow: View {
    enum Mark { case coming, arrived, working, done, cutShort, needsYou }

    let title: String
    let mark: Mark
    let ago: String?
    let line: String?
    var goesBack = false

    var body: some View {
        HStack(spacing: StatusMark.gap) {
            StatusMark(mark: mark)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .medium)).panelInk(.plain).lineLimit(1)
                if let line { Text(line).font(.system(size: 11)).panelInk(lineInk).lineLimit(1) }
            }
            Spacer(minLength: 4)
            if let ago { Text(ago).font(.system(size: 11)).panelInk(.quiet).lineLimit(1).layoutPriority(1) }
            if goesBack { Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .semibold)).panelInk(.quiet) }
        }
        .panelRow()
    }

    private var lineInk: PanelInk.Tone {
        switch mark {
        case .needsYou, .arrived: .waiting
        case .coming: .besideLight
        case .working, .done, .cutShort: .quiet
        }
    }
}

extension StatusRow.Mark {
    init(_ task: AgentTaskRow) { self = task.isCutShort ? .cutShort : Self(task.progress, returns: task.returns) }

    init(_ progress: AgentSession.Progress, returns: AgentTaskReturn? = nil) {
        switch (progress, returns?.stage) {
        case (.needsYou, _): self = .needsYou
        case (.working, .some): self = .coming
        case (.working, nil): self = .working
        case (.done, .waiting?): self = .arrived
        case (.done, _): self = .done
        }
    }
}

struct StatusMark: View {
    let mark: StatusRow.Mark
    @Environment(\.rowIsChosen) private var chosen
    @Environment(\.colorScheme) private var scheme
    static let width: CGFloat = 18
    static let gap: CGFloat = 9

    var body: some View {
        shape.frame(width: Self.width, height: 20).accessibilityHidden(true)
    }

    @ViewBuilder
    private var shape: some View {
        switch mark {
        case .coming: caret.background(alignment: .leading) { if !chosen { light } }
        case .arrived: caret
        case .working: WorkingRing()
        case .done: Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).panelInk(.done)
        case .cutShort: Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).panelInk(.failed)
        case .needsYou: Image(systemName: "circle.fill").font(.system(size: 8)).panelInk(.waiting)
        }
    }

    private var caret: some View {
        Capsule().fill(Color(nsColor: NSColor(PanelLight.caret(dark: scheme == .dark && !chosen))))
            .frame(width: CaretLight.caret.width, height: CaretLight.caret.height)
            .frame(width: Self.width)
    }

    private var light: some View {
        CaretLight(ground: scheme == .dark ? .dark : .light)
            .frame(width: CaretLight.room.width, height: CaretLight.room.height)
    }
}

private struct WorkingRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().stroke(lineWidth: 2).opacity(0.25)
            if reduceMotion { WorkingArc(turned: false) } else { TurningArc() }
        }
        .panelInk(.quiet)
        .frame(width: 13, height: 13)
    }
}

private struct WorkingArc: View {
    let turned: Bool

    var body: some View {
        Circle().trim(from: 0, to: 0.3).stroke(style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .rotationEffect(.degrees(turned ? 270 : -90))
    }
}

private struct TurningArc: View {
    @State private var turned = false

    var body: some View {
        WorkingArc(turned: turned)
            .onAppear { withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { turned = true } }
    }
}

struct CaretLight: NSViewRepresentable {
    static let caret = CGSize(width: 2, height: 18)
    static let room = CGSize(width: 200, height: 46)
    let ground: PanelLight.Ground

    func makeNSView(context: Context) -> CaretLightView { CaretLightView() }

    func updateNSView(_ view: CaretLightView, context: Context) { view.ground = ground }
}

final class CaretLightView: NSView {
    private let light = PanelLightView(frame: .zero), fade = CAGradientLayer()
    var ground = PanelLight.Ground.dark { didSet { if ground != oldValue { needsLayout = true } } }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.mask = fade
        (fade.startPoint, fade.endPoint) = (CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5))
        fade.colors = [1, 1, PanelLight.shareUnderTitle].map { CGColor(gray: 0, alpha: $0) }
        addSubview(light)
        light.displayOptionsChanged = { [weak self] in self?.needsLayout = true }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        light.isHidden = !CandidateView.seesThrough
        guard !light.isHidden else { return light.still() }
        let caret = CGRect(origin: CGPoint(x: (StatusMark.width - CaretLight.caret.width) / 2, y: (bounds.height - CaretLight.caret.height) / 2),
                           size: CaretLight.caret)
        fadeWhereTheTitleBegins(from: caret.maxX)
        light.show(PanelLightView.Place(caret: caret, reach: .beforeTitle, ground: ground), in: bounds, typed: "", moves: !CandidateView.reducesMotion)
    }

    private func fadeWhereTheTitleBegins(from caret: CGFloat) {
        let title = StatusMark.width + StatusMark.gap, width = max(bounds.width, 1)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = bounds
        fade.locations = [0, (caret + title) / 2 / width, title / width].map { NSNumber(value: $0) }
        CATransaction.commit()
    }
}

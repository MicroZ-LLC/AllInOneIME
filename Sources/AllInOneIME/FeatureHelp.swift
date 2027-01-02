import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct FeatureHelp: Equatable {
    var title: String
    var line: String
    var note: String?
    var demo: FeatureDemo?
    var feature: NewFeature?
}

extension SettingsSpot {
    var demo: FeatureDemo? {
        switch self {
        case .magicKey: return .magicKey
        case .autocomplete: return .autocomplete
        case .voiceInput: return .voice
        case .clipboardHistory: return .clipboard
        case .hideSensitive: return .hideSensitive
        case .translateAsYouType: return .translate
        default: return nil
        }
    }

    var promise: String? {
        switch self {
        case .pageContext:
            return UIText.triggered(tr("打 @ 以后读这个窗口里看得到的文字（不读密码框），需要时随请求发给 AI。",
                                       "After @, the text you can see in this window is read (never a password field) and sent to the AI when a request needs it."))
        case .installID: return tr("不含其他信息，只用来统计安装数。", "Nothing else is sent; it only counts installs.")
        default: return nil
        }
    }

    var help: FeatureHelp? {
        let feature = NewFeature.allCases.first { $0.spot == self }
        guard let demo else { return note.map { FeatureHelp(title: title, line: $0, feature: feature) } }
        return FeatureHelp(title: title, line: demo.line, note: demoNote, demo: demo, feature: feature)
    }

    private var demoNote: String? {
        switch self {
        case .magicKey, .autocomplete: return nil
        case .voiceInput: return VoiceInputText.handsFree
        default: return note
        }
    }
}

struct HelpMark: View {
    typealias Clock = @MainActor (FeatureDemo, TimeInterval) -> TimeInterval

    let help: FeatureHelp
    var clock: Clock = { $0.time(after: $1) }
    @StateObject var hover = HoverOpening()
    @ObservedObject var news = NewFeatures.shared

    static let size: CGFloat = 24

    private var isNew: Bool { help.feature.map { news.marked.contains($0) } ?? false }

    private var ink: Color { hover.open ? .settingsAccent : isNew ? Color(nsColor: NewMark.color) : .quietText }

    var body: some View {
        Button { hover.show() } label: {
            Image(systemName: isNew ? "info.circle.fill" : "info.circle").font(.system(size: 13)).foregroundStyle(ink)
                .frame(width: Self.size, height: Self.size)
                .background(Circle().fill(Color.primary.opacity(hover.open ? 0.1 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .environment(\.isEnabled, true)
        .onHover { hover.pointer(over: .icon, $0) }
        .popover(isPresented: $hover.open, arrowEdge: .bottom) {
            HelpBubble(help: help, clock: clock, hover: hover).onHover { hover.pointer(over: .popover, $0) }
        }
        .onDisappear { hover.leave() }
        .onChange(of: hover.open) { _, open in if open, let feature = help.feature { news.settle(feature) } }
        .accessibilityLabel(NewMark.spoken(tr("\(help.title)是做什么的", "What \(help.title) does"), isNew))
        .accessibilityHint(help.line)
    }
}

struct HelpBubble: View {
    let help: FeatureHelp
    let clock: HelpMark.Clock
    @ObservedObject var hover: HoverOpening
    @State private var began = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let demo = help.demo {
                picture(demo).accessibilityHidden(true)
                Text(help.line).font(.system(size: 14, weight: .medium)).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(help.line).fixedSize(horizontal: false, vertical: true)
            }
            if let note = help.note {
                Text(note).font(.callout).foregroundStyle(Color.quietText).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(width: help.demo == nil ? 260 : FeatureDemo.size.width, alignment: .leading)
        .padding(12)
        .onAppear { began = .now }
        .onChange(of: hover.open) { _, open in if open { began = .now } }
    }

    @ViewBuilder private func picture(_ demo: FeatureDemo) -> some View {
        if reduceMotion {
            FeatureDemoView(demo: demo, time: demo.still)
        } else {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !hover.open)) { context in
                FeatureDemoView(demo: demo, time: clock(demo, context.date.timeIntervalSince(began)))
            }
        }
    }
}

struct HelpTitle: View {
    let title: String
    let help: FeatureHelp

    var body: some View {
        Text(title).overlay(alignment: .trailing) {
            HelpMark(help: help).fixedSize().alignmentGuide(.trailing) { $0[.leading] - 1 }
        }
        .padding(.trailing, HelpMark.size)
        .fixedSize(horizontal: false, vertical: true)
    }
}

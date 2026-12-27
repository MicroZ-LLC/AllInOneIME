import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

struct AutocompleteExampleText: Equatable {
    var typed: String
    var suggestion: String
    var line: String

    static var current: AutocompleteExampleText {
        AutocompleteExampleText(
            typed: tr("这周五晚上我们", "Can we push the deadline to"), suggestion: tr("一起去吃火锅吧？", " next Wednesday?"),
            line: tr("停一下，按 Tab 接受灰字", "Pause, then press Tab to take it"))
    }

    var timeline: AutocompleteExampleTimeline { AutocompleteExampleTimeline(letters: typed.count) }
}

struct AutocompleteExampleTitle: View {
    typealias Play = @MainActor (AutocompleteExampleTimeline, TimeInterval) -> AutocompleteExampleMoment

    let title: Text
    var play: Play = { $0.moment(at: $1) }
    @StateObject var hover = HoverOpening()

    private static let gap: CGFloat = 5
    private static let reach: CGFloat = 4

    var body: some View {
        title.overlay(alignment: .trailing) {
            icon.fixedSize().alignmentGuide(.trailing) { $0[.leading] - Self.gap + Self.reach }
        }
    }

    private var icon: some View {
        Button {
            hover.show()
        } label: {
            Image(systemName: "info.circle").foregroundStyle(.secondary).padding(Self.reach).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .environment(\.isEnabled, true)
        .onHover { hover.pointer(over: .icon, $0) }
        .popover(isPresented: $hover.open, arrowEdge: .bottom) {
            AutocompleteExample(text: .current, play: play, hover: hover).onHover { hover.pointer(over: .popover, $0) }
        }
        .onDisappear { hover.leave() }
        .accessibilityLabel(tr("示例", "Example"))
        .accessibilityHint(AutocompleteExampleText.current.line)
    }
}

struct AutocompleteExample: View {
    let text: AutocompleteExampleText
    let play: AutocompleteExampleTitle.Play
    @ObservedObject var hover: HoverOpening
    @State private var began = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Group {
                if reduceMotion {
                    AutocompleteExampleField(text: text, moment: text.timeline.still)
                } else {
                    TimelineView(.animation(minimumInterval: 1 / 30, paused: !hover.open)) { context in
                        AutocompleteExampleField(text: text, moment: play(text.timeline, context.date.timeIntervalSince(began)))
                    }
                }
            }
            .accessibilityHidden(true)
            Text(text.line).font(.callout).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(minWidth: 300, alignment: .leading)
        .fixedSize()
        .onAppear { began = .now }
        .onChange(of: hover.open) { _, open in if open { began = .now } }
    }
}

struct AutocompleteExampleField: View {
    let text: AutocompleteExampleText
    let moment: AutocompleteExampleMoment

    private static let fontSize: CGFloat = 12
    private static let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)

    var body: some View {
        ZStack(alignment: .leading) {
            sentence(typed: text.typed, suggestion: suggestion(taken: false)).hidden()
            sentence(typed: String(text.typed.prefix(moment.typedLetters)), suggestion: suggestion(taken: moment.taken))
        }
        .font(.system(size: Self.fontSize))
        .lineLimit(1)
        .padding(.horizontal, 9).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Self.shape.fill(Color(nsColor: .textBackgroundColor)))
        .overlay(Self.shape.strokeBorder(Color(nsColor: .separatorColor)))
    }

    private func sentence(typed: String, suggestion: some View) -> some View {
        HStack(spacing: 0) {
            Text(typed).overlay(alignment: .trailing) { if !moment.taken { caret } }
            suggestion
        }
        .fixedSize()
    }

    @ViewBuilder private func suggestion(taken: Bool) -> some View {
        if taken {
            Text(text.suggestion).overlay(alignment: .trailing) { caret }
        } else {
            HStack(spacing: 6) {
                Text(text.suggestion)
                AutocompleteExampleKey(pressed: moment.keyPressed, fontSize: Self.fontSize)
            }
            .foregroundStyle(Color(nsColor: .suggestionGray))
            .opacity(moment.suggestionOpacity)
        }
    }

    private var caret: some View {
        Capsule().fill(Color(nsColor: .textInsertionPointColor)).frame(width: 1.5, height: Self.fontSize + 4).offset(x: 1)
            .opacity(moment.caretShown ? 1 : 0)
    }
}

struct AutocompleteExampleKey: View {
    let pressed: Bool
    let fontSize: CGFloat

    private static let shape = RoundedRectangle(cornerRadius: 3)

    var body: some View {
        Text(verbatim: "Tab")
            .font(.system(size: max(fontSize * 0.6, 8), weight: .medium))
            .padding(.horizontal, 4).padding(.vertical, 1)
            .foregroundStyle(Color(nsColor: pressed ? .textBackgroundColor : .suggestionGray))
            .background(Self.shape.fill(Color(nsColor: .suggestionGray).opacity(pressed ? 1 : 0)))
            .overlay(Self.shape.strokeBorder(Color(nsColor: .suggestionGray).opacity(pressed ? 1 : 0.6)))
            .scaleEffect(pressed ? 0.9 : 1)
    }
}

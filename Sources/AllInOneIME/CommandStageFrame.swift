import AllInOneIMECore
import SwiftUI

struct CommandStageFrame<Actions: View, Right: View, Facts: View>: View {
    let icon: IconToken
    let title: String
    let name: String
    let compact: Bool
    @ViewBuilder let actions: Actions
    @ViewBuilder let right: Right
    @ViewBuilder let facts: Facts

    private var padding: CGFloat { compact ? 12 : 18 }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: compact ? 16 : 24) {
                who.frame(width: compact ? 124 : 140, alignment: .leading).frame(maxHeight: .infinity, alignment: .top)
                right.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .padding(padding)
            .frame(height: compact ? 184 : 224)
            Divider().padding(.horizontal, 12)
            facts.padding(.horizontal, padding).padding(.vertical, compact ? 6 : 9)
        }
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var who: some View {
        VStack(alignment: .leading, spacing: compact ? 2 : 4) {
            LightTile(icon, size: compact ? 40 : 56).padding(.bottom, 2)
            Text(title).font(compact ? .headline : .title3.bold()).lineLimit(2).help(title)
            let below = CommandTileLook.nameBelow(name, title: title)
            if !below.isEmpty { Text(below).foregroundStyle(Color.quietText).lineLimit(1).help(below) }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: compact ? 4 : 6) { actions }
        }
    }
}

struct StageMainButton: View {
    let title: String
    let subject: String
    let action: () -> Void

    init(_ title: String, of subject: String, action: @escaping () -> Void) {
        (self.title, self.subject, self.action) = (title, subject, action)
    }

    var body: some View {
        Button(action: action) { Text(title).padding(.horizontal, 6) }
            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large)
            .accessibilityLabel(title + " " + subject)
    }
}

struct InstalledMark: View {
    var body: some View { Label(tr("已安装", "Installed"), systemImage: "checkmark").foregroundStyle(Color.quietText) }
}

struct StageFacts: View {
    let symbol: String
    let left: String
    let right: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol).frame(width: 16).accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Text(left).fixedSize()
                    Spacer(minLength: 0)
                    Text(right).fixedSize()
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(left).fixedSize(horizontal: false, vertical: true)
                    Text(right).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .font(.subheadline).foregroundStyle(Color.quietText)
    }
}

struct StageSummary: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View { Text(text).font(.title3).fixedSize(horizontal: false, vertical: true) }
}

struct StillExample: View {
    let name: String
    let sample: PluginSample
    let lines: Int

    var body: some View {
        StagePanel(result: sample.result, error: nil, lines: lines) {
            HStack {
                Text(sample.typed.isEmpty ? name : name + " " + sample.typed).lineLimit(1)
                Spacer(minLength: 8)
                Text(tr("示例", "Example", key: "pluginLibrary.example")).font(.caption).foregroundStyle(Color.quietText)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("示例：", "Example: ") + name + " " + sample.typed + (sample.result.map { " → " + $0 } ?? ""))
    }
}

struct ErrorLine: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle").foregroundStyle(Color.errorText).font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct StagePanel<Field: View>: View {
    let result: String?
    let error: String?
    var running = false
    let lines: Int
    @ViewBuilder let field: Field

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            field.padding(.horizontal, 10).padding(.top, 8)
            row.frame(minHeight: 30).padding([.horizontal, .bottom], 5)
        }
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.10), radius: 8, y: 3)
    }

    @ViewBuilder private var row: some View {
        if let result {
            HStack(spacing: 8) {
                Text("1").font(.caption.bold()).accessibilityHidden(true)
                Text(result).lineLimit(lines).truncationMode(.tail).textSelection(.enabled).help(result)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Color(nsColor: .selectedContentBackgroundColor), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        } else if running {
            ProgressView().controlSize(.small).padding(.horizontal, 10)
        } else if let error {
            ErrorLine(error).lineLimit(lines).textSelection(.enabled).padding(.horizontal, 5).help(error)
        } else {
            Color.clear.frame(height: 30)
        }
    }
}

import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct CommandStageFrame<Actions: View, Right: View, Facts: View>: View {
    let icon: IconToken
    let title: String
    let name: String
    let compact: Bool
    @ViewBuilder let actions: Actions
    @ViewBuilder let right: Right
    @ViewBuilder let facts: Facts

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 16) {
                LightTile(icon, size: compact ? 44 : 56)
                VStack(alignment: .leading, spacing: 8) {
                    heading
                    right.frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            if Facts.self != EmptyView.self { facts }
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: compact ? 132 : 150, alignment: .topLeading)
        .blockGround(lit: true)
    }

    private var heading: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: compact ? 16 : 19, weight: .semibold)).lineLimit(1).help(title)
            let below = CommandTileLook.nameBelow(name, title: title)
            if !below.isEmpty { Text(below).foregroundStyle(Color.quietText).lineLimit(1).help(below) }
            Spacer(minLength: 8)
            HStack(spacing: 6) { actions }.buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.regular).fixedSize()
        }
        .frame(minHeight: 24)
    }
}

struct StageMainButton: View {
    let title: String
    let subject: String
    let action: () -> Void

    init(_ title: String, of subject: String, action: @escaping () -> Void) { (self.title, self.subject, self.action) = (title, subject, action) }

    var body: some View {
        Button(title, action: action).buttonStyle(.borderedProminent)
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

    var body: some View { Text(text).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true) }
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
        .background(Color.settings { $0 ? .init(hex: 0x272836) : .init(hex: 0xFFFFFF) }, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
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
            .foregroundStyle(Color(PanelLight.chosenInk))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Color.settings { PanelLight.chosenFill(dark: $0) }, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        } else if running {
            ProgressView().controlSize(.small).padding(.horizontal, 10)
        } else if let error {
            ErrorLine(error).lineLimit(lines).textSelection(.enabled).padding(.horizontal, 5).help(error)
        } else {
            Color.clear.frame(height: 30)
        }
    }
}

import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

struct ScriptPlayground: View {
    @ObservedObject var maker: ScriptMakerModel
    let trigger: String
    let service: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let draft = maker.latest { heading(draft) }
            HStack(alignment: .top, spacing: 16) {
                ScriptRequests(maker: maker, service: service).frame(width: 240)
                Divider()
                if case let .network(draft) = maker.phase {
                    ScriptNetwork(draft: draft, asksAgain: maker.asksAgain)
                } else {
                    ScriptChecks(maker: maker, bench: maker.bench)
                }
            }
            .frame(maxHeight: .infinity)
            if let draft = maker.latest, maker.phase == .ready(maker.versions[maker.chosen].ready) { ScriptCode(draft: draft) }
        }
    }

    private func heading(_ draft: ScriptDraft) -> some View {
        HStack(spacing: 10) {
            LightTile(IconToken.plugin(InstalledPlugin(manifest: draft.manifest, directory: PluginStore.directory, isLocal: true)), size: 32)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(trigger + draft.name).font(.body.weight(.semibold))
                    if let summary = draft.manifest.summary { Text(summary.text(chinese: UIText.chinese)).foregroundStyle(Color.quietText) }
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: draft.hosts.isEmpty ? "lock" : "network").frame(width: 16).accessibilityHidden(true)
                    Text(Self.reach(draft.hosts))
                }
                .font(.subheadline).foregroundStyle(Color.quietText)
            }
        }
    }

    static func reach(_ hosts: [String]) -> String {
        hosts.isEmpty
            ? tr("不联网，只在这台 Mac 上运行", "No network: it stays on this Mac")
            : tr("只连 \(hosts.joined(separator: "、"))", "Connects only to \(hosts.joined(separator: ", "))")
    }
}

struct ScriptRequests: View {
    @ObservedObject var maker: ScriptMakerModel
    let service: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("提需求", "Request")).font(.headline)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(Array(maker.versions.enumerated()), id: \.offset) { index, version in row(index, version) }
                    if maker.versions.isEmpty { Text(maker.wish).lineLimit(6).frame(maxWidth: .infinity, alignment: .leading).padding(8) }
                }
            }
            .disabled(maker.isBusy)
            if !maker.versions.isEmpty {
                ScriptField(title: tr("想改哪里，直接说", "Say what to change"), text: $maker.change,
                            prompt: tr("比如：后面加上「北京时间」", "e.g. Add “Beijing time” at the end"), lines: 2...4)
                    .onSubmit { maker.ask() }
                    .disabled(maker.isBusy)
            }
            HStack {
                if case let .working(step) = maker.phase {
                    ProgressView().controlSize(.small)
                    Text(ScriptMakerSheet.title(step)).font(.subheadline)
                }
                Spacer(minLength: 0)
                if !maker.versions.isEmpty {
                    Button(ScriptMakerSheet.changeIt) { maker.ask() }.disabled(!maker.canAsk || maker.isBusy)
                }
            }
            if case .working = maker.phase { ScriptNote(tr("可能要几分钟，可以先做别的。", "This can take a few minutes; you can do something else.")) }
            if maker.cannotWrite == nil {
                ScriptNote(tr("这句话、定下的例子和脚本会发给 \(service)。", "This, the examples you marked and the script go to \(service)."))
            }
        }
    }

    private func row(_ index: Int, _ version: ScriptMakerModel.Version) -> some View {
        let isChosen = index == maker.chosen
        return Button { maker.choose(index) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("版本 \(index + 1)", "Version \(index + 1)")).font(.caption.weight(.medium)).foregroundStyle(Color.quietText)
                Text(version.said).lineLimit(3).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(isChosen ? Color.accentColor.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

struct ScriptChecks: View {
    @ObservedObject var maker: ScriptMakerModel
    @ObservedObject var bench: ScriptBench
    @FocusState private var typing: ScriptRow.ID?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr("验证", "Try It")).font(.headline)
                Text(summary).font(.subheadline).foregroundStyle(Color.quietText)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if maker.versions.isEmpty { first }
                    ForEach(bench.rows) { ScriptCheckRow(bench: bench, row: $0, typing: $typing) }
                }
            }
            if bench.needsReturn { ScriptNote(tr("这个命令要联网：打好后按回车才会试。", "This command uses the network: press Return to try what you typed.")) }
            HStack {
                Button(tr("再试一种说法", "Try Another Input"), action: another).disabled(!bench.canAdd || maker.versions.isEmpty)
                Spacer(minLength: 0)
                if !bench.wrong.isEmpty {
                    Button(tr("让 AI 改对这 \(bench.wrong.count) 个", "Let AI Fix These (\(bench.wrong.count))")) { maker.fix() }.disabled(!maker.canFix)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .disabled(maker.isWorking)
    }

    private func another() {
        bench.add()
        let added = bench.rows.last?.id
        DispatchQueue.main.async { typing = added }
    }

    private var first: some View {
        HStack(spacing: 8) {
            Text(maker.typed)
            Image(systemName: "arrow.right").imageScale(.small).foregroundStyle(Color.quietText).accessibilityHidden(true)
            Text(maker.wanted).foregroundStyle(Color.quietText)
        }
        .padding(8)
    }

    private var summary: String {
        let right = bench.count(.right), wrong = bench.count(.wrong), unseen = bench.count(.unseen)
        return [
            right > 0 ? tr("\(right) 个对", "\(right) right") : nil,
            wrong > 0 ? tr("\(wrong) 个不对", "\(wrong) wrong") : nil,
            unseen > 0 ? tr("\(unseen) 个等你看", "\(unseen) for you to check") : nil,
        ].compactMap { $0 }.joined(separator: " · ")
    }
}

struct ScriptNetwork: View {
    let draft: ScriptDraft
    let asksAgain: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Label(tr("这个脚本要连：", "This script connects to:"), systemImage: "network").font(.body.weight(.medium))
                ForEach(draft.hosts, id: \.self) { Text($0).font(.body.monospaced()).textSelection(.enabled).padding(.leading, 26) }
                if asksAgain {
                    ScriptNote(tr("AI 换了要连的网站，所以再问一次。", "The AI changed the sites it uses, so this asks again."))
                }
                ScriptNote(tr("只能连这些网站，你在命令后面打的内容可能会发给它们。允许之前，它不会联网，也不会运行。",
                              "It can reach only these sites, and what you type after the command may be sent to them. Until you allow it, it neither connects nor runs."))
                ScriptCode(draft: draft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct ScriptCheckRow: View {
    @ObservedObject var bench: ScriptBench
    let row: ScriptRow
    var typing: FocusState<ScriptRow.ID?>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                input
                Image(systemName: "arrow.right").imageScale(.small).foregroundStyle(Color.quietText).accessibilityHidden(true)
                shown.frame(maxWidth: .infinity, alignment: .leading)
                marks
            }
            if row.wanted != nil || row.refuses, row.verdict != .right, row.shown != .running { expected }
            if let earlier = row.earlier, row.result != nil { ScriptNote(tr("之前是「\(earlier)」，这样对吗？", "It was “\(earlier)”. Is this right?")) }
        }
        .padding(8)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var input: some View {
        TextField(tr("我会打", "I type"), text: Binding(get: { row.typed }, set: { bench.type($0, in: row.id) }), prompt: Text(tr("我会打", "I type")), axis: .vertical)
            .lineLimit(1...3)
            .focused(typing, equals: row.id)
            .onSubmit { bench.submit(row.id) }
            .textFieldStyle(.roundedBorder).labelsHidden().frame(width: 180)
    }

    @ViewBuilder private var shown: some View {
        switch row.shown {
        case .waiting: Text(verbatim: "").accessibilityHidden(true)
        case .running: ProgressView().controlSize(.small)
        case let .result(result): Text(result).lineLimit(4).textSelection(.enabled).help(result)
        case let .refused(reason): Text(reason).font(.subheadline).foregroundStyle(Color.errorText).lineLimit(3).help(reason)
        }
    }

    private var expected: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(tr("应该是", "Should be")).font(.subheadline).foregroundStyle(Color.quietText)
            TextField(tr("应该是", "Should be"), text: Binding(get: { row.wanted ?? "" }, set: { bench.want($0, in: row.id) }), axis: .vertical)
                .lineLimit(1...3).textFieldStyle(.roundedBorder).labelsHidden()
            Toggle(tr("不该认", "Refuse It"), isOn: Binding(get: { row.refuses }, set: { $0 ? bench.wantRefusal(row.id) : bench.markWrong(row.id) }))
                .toggleStyle(.checkbox).font(.subheadline)
        }
    }

    private var marks: some View {
        HStack(spacing: 6) {
            mark("checkmark.circle", tr("对", "Right"), isOn: row.verdict == .right, Color.doneText) { bench.markRight(row.id) }
                .disabled(row.result == nil && row.refusal == nil)
            mark("xmark.circle", tr("不对", "Wrong"), isOn: row.verdict == .wrong, Color.errorText) { bench.markWrong(row.id) }.disabled(row.isBlank)
            mark("minus.circle", tr("删掉这行", "Remove This Row"), isOn: false) { bench.remove(row.id) }
        }
    }

    private func mark(_ symbol: String, _ name: String, isOn: Bool, _ ink: Color = .quietText, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: isOn ? symbol + ".fill" : symbol).foregroundStyle(isOn ? ink : Color.quietText).accessibilityLabel(name)
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct ScriptField: View {
    let title: String
    @Binding var text: String
    let prompt: String
    let lines: ClosedRange<Int>

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.medium))
            TextField(title, text: $text, prompt: Text(prompt), axis: .vertical)
                .lineLimit(lines).textFieldStyle(.plain).labelsHidden()
                .padding(.horizontal, 8).padding(.vertical, 6)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.separator))
        }
    }
}

struct ScriptNote: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.subheadline).foregroundStyle(Color.quietText).fixedSize(horizontal: false, vertical: true)
    }
}

struct ScriptCode: View {
    let draft: ScriptDraft
    @State private var isShown = false

    var body: some View {
        DisclosureGroup(tr("看代码", "Show Code"), isExpanded: $isShown) {
            ScrollView {
                Text(draft.source).font(.caption.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 150)
        }
    }
}

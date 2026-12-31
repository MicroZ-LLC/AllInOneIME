import AllInOneIMECore
import AllInOneIMEMac
import SwiftUI

@MainActor
final class SpeechModelDownload: ObservableObject {
    static let shared = SpeechModelDownload()
    @Published private(set) var progress: Double?
    @Published private(set) var failure: String?
    @Published private(set) var isInstalled = false
    private var running: Task<Void, Never>?

    func look() {
        Task { isInstalled = await Task.detached { SpeechModel().isInstalled }.value }
    }

    func start() {
        guard running == nil else { return }
        (progress, failure) = (0, nil)
        running = Task {
            do {
                try await SpeechModel().download { share in Task { @MainActor in SpeechModelDownload.shared.reached(share) } }
                SpeechHelper.shared.warmUp()
            } catch where Task.isCancelled {
                log.notice("the speech model's download was stopped")
            } catch {
                log.error("speech model download failed: \(String(describing: error), privacy: .public)")
                failure = tr("语音模型下载失败：", "Speech model download failed: ") + UIText.describe(error)
            }
            (progress, running) = (nil, nil)
            look()
        }
    }

    func remove() {
        running?.cancel()
        Task {
            await Task.detached {
                do { try SpeechModel().remove() } catch {
                    log.error("the speech model wasn't removed: \(String(describing: error), privacy: .public)")
                }
            }.value
            look()
        }
    }

    private func reached(_ share: Double) {
        if running != nil { progress = share }
    }
}

struct SpeechModelRow: View {
    @ObservedObject private var download = SpeechModelDownload.shared

    var body: some View {
        LabeledContent(tr("语音模型（约 1 GB）", "Speech model (about 1 GB)")) {
            if let progress = download.progress {
                HStack {
                    ProgressView(value: progress).frame(width: 120)
                    Text(String(format: "%.0f%%", progress * 100)).foregroundStyle(.secondary).monospacedDigit()
                }
            } else if download.isInstalled {
                Button(tr("删除", "Delete")) { download.remove() }
            } else {
                Button(tr("下载（只需一次）", "Download (once)")) { download.start() }
            }
        }
        .onAppear { download.look() }
        if let failure = download.failure { Text(failure).foregroundStyle(Color.errorText) }
    }
}

import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import SwiftUI

extension SettingsView {
    @ViewBuilder
    var hostedSettings: some View {
        if model.isSignedIn, let account = model.account {
            accountRow(account.email ?? "")
            LabeledContent(tr("今天免费", "Free today")) {
                Text("\(account.freeRemaining) / \(account.freeLimit)").monospacedDigit()
            }
            LabeledContent(tr("订阅剩余", "Subscription")) {
                Text(account.isSubscribed || account.credits > 0 ? "\(account.credits)" : tr("未订阅", "None", key: "account.notSubscribed")).monospacedDigit()
            }
            HStack {
                if account.isSubscribed, !HostedService.portalLink.isEmpty {
                    Button(tr("管理订阅", "Manage Subscription")) { model.manageSubscription() }
                } else if !account.isSubscribed, !HostedService.paymentLink.isEmpty {
                    Button(tr("订阅：$3/月 3000 次", "Subscribe: $3/month for 3000")) { model.subscribe() }
                }
                Button(tr("刷新", "Refresh")) { model.refreshAccount() }
            }
            Text(tr("先用每天的免费次数，用完再用订阅的次数。付款在浏览器里完成，完成后点「刷新」。",
                    "The day's free requests are used first, then the subscription's. Payment happens in the browser; click Refresh afterwards."))
                .font(BlockLayout.note).foregroundStyle(.secondary)
        } else if model.isSignedIn {
            accountRow(model.signedInLine)
            Button(tr("刷新", "Refresh")) { model.refreshAccount() }
        } else {
            HStack { signInButtons(choosing: true) }
            Text(tr("登录后每天免费 200 次，不用自己的 AWS 或 API key。",
                    "Signed in, you get 200 free requests a day, without an AWS account or API key of your own."))
                .font(BlockLayout.note).foregroundStyle(.secondary)
        }
        if let error = model.accountError { Text(error).foregroundStyle(Color.errorText) }
    }

    private func accountRow(_ name: String) -> some View {
        LabeledContent(tr("账号", "Account")) {
            HStack {
                Text(name).textSelection(.enabled)
                Button(tr("退出", "Sign Out")) { model.signOut() }.disabled(model.accountBusy)
            }
        }
    }

    @ViewBuilder
    var appleSettings: some View {
        let availability = AppleModel.system.availability
        if availability == .available {
            Text(tr("✓ 这台 Mac 上可以使用", "✓ Ready on this Mac")).foregroundStyle(Color.doneText)
        } else {
            Text(UIText.describe(AppleModelError.unavailable(availability))).foregroundStyle(Color.warningText)
            if availability != .deviceNotEligible, availability != .unsupportedSystem {
                Button(tr("打开「Apple 智能与 Siri」设置…", "Open Apple Intelligence & Siri Settings…")) {
                    NSWorkspace.shared.openWithoutWaiting(AppleModel.settingsURL)
                }
            }
        }
        let context = "\(AppleModel.system.contextSize / 1024)K"
        Text(tr("这台 Mac 自带的模型：免费，文字不离开这台 Mac，但比云端的模型小（上下文约 \(context) tokens）。",
                "The model built into this Mac: free, and nothing leaves the Mac, but smaller than the cloud models (about \(context) tokens of context)."))
            .font(BlockLayout.note).foregroundStyle(.secondary)
    }
}

import AllInOneIMEMac
import AppKit
import SwiftUI

enum KeyboardLockText {
    static var menuItem: String { tr("锁住键盘（擦键盘用）", "Lock Keyboard to Clean It") }
    static var lockedTitle: String { tr("键盘已锁住，可以擦了", "The keyboard is locked. Wipe away.") }
    static var openedTitle: String { tr("键盘可以用了", "The keyboard is back") }
    static var howToUnlock: String { tr("擦完用鼠标按住上面的锁 3 秒", "When you're done, press and hold the lock with the mouse for 3 seconds") }
    static var power: String { tr("电源键（触控 ID）不受影响", "The power button (Touch ID) still works") }
    static var unlock: String { tr("解锁键盘", "Unlock the keyboard") }
    static var refusedTitle: String { tr("键盘没有锁住", "The keyboard isn't locked") }

    static func timeLeft(_ seconds: Int) -> String {
        let clock = Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
        return tr("\(clock) 后自动解锁", "Unlocks by itself in \(clock)")
    }

    static func reason(_ refusal: KeyboardLock.Refusal) -> String {
        switch refusal {
        case .accessibility:
            [tr("先在系统设置的「隐私与安全性 → 辅助功能」里允许 AllInOneIME，再锁一次。",
                "Allow AllInOneIME in System Settings → Privacy & Security → Accessibility, then lock it again."),
             AccessibilityPane.renamed()].compactMap { $0 }.joined(separator: "\n")
        case .passwordField:
            tr("有 App 正在等你输入密码，这时 macOS 不让拦住按键。先离开密码框，再锁一次。",
               "An app is waiting for a password, and macOS lets nothing hold back keys then. Leave the password field, then lock it again.")
        case .system:
            tr("AllInOneIME 没能拦住按键，请再锁一次。", "AllInOneIME couldn't hold back the keys. Try again.")
        }
    }
}

enum KeyboardLockCard: Equatable {
    case locked(secondsLeft: Int)
    case opening
    case refused(KeyboardLock.Refusal)

    var secondsLeft: Int? {
        if case let .locked(seconds) = self { seconds } else { nil }
    }
}

struct KeyboardLockView: View {
    let card: KeyboardLockCard
    let unlock: () -> Void
    let close: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).onTapGesture { if case .refused = card { close() } }
            if case let .refused(refusal) = card {
                RefusedCard(refusal: refusal, close: close)
            } else {
                LockedCard(secondsLeft: card.secondsLeft, unlock: unlock)
            }
        }
        .ignoresSafeArea()
    }
}

private struct LockedCard: View {
    let secondsLeft: Int?
    let unlock: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text(secondsLeft == nil ? KeyboardLockText.openedTitle : KeyboardLockText.lockedTitle)
                .font(.system(size: 17, weight: .semibold)).multilineTextAlignment(.center)
            HoldToUnlock(opening: secondsLeft == nil, unlock: unlock).padding(.top, -8).padding(.bottom, 4)
            VStack(spacing: 14) {
                Text(KeyboardLockText.howToUnlock).font(.system(size: 13, weight: .medium)).multilineTextAlignment(.center)
                VStack(spacing: 3) {
                    Text(KeyboardLockText.timeLeft(secondsLeft ?? 0)).monospacedDigit()
                    Text(KeyboardLockText.power)
                }
                .font(.system(size: 11)).foregroundStyle(Color.panelQuiet)
            }
            .fixedSize(horizontal: false, vertical: true)
            .opacity(secondsLeft == nil ? 0 : 1)
        }
        .keyboardLockCard()
    }
}

private struct HoldToUnlock: View {
    let opening: Bool
    let unlock: () -> Void
    @State private var pressing = false
    private static let reach: CGFloat = 80

    var body: some View {
        KeyboardLockDrawing(pressed: pressing || opening ? 1 : 0, opened: opening ? 1 : 0)
            .animation(opening ? nil : pressing ? .linear(duration: KeyboardLock.pressToUnlock) : .easeOut(duration: 0.25), value: pressing)
            .animation(CandidateView.reducesMotion ? nil : .linear(duration: KeyboardLockPicture.opening), value: opening)
            .scaleEffect(pressing && !CandidateView.reducesMotion ? 0.98 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: pressing)
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: KeyboardLock.pressToUnlock, maximumDistance: Self.reach, perform: unlock) { pressing = $0 }
            .accessibilityElement()
            .accessibilityLabel(KeyboardLockText.unlock)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { unlock() }
    }
}

private struct RefusedCard: View {
    let refusal: KeyboardLock.Refusal
    let close: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text(KeyboardLockText.refusedTitle).font(.system(size: 17, weight: .semibold))
            Text(KeyboardLockText.reason(refusal)).font(.system(size: 13)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button(tr("关闭", "Close"), action: close)
                if refusal == .accessibility {
                    Button(tr("打开系统设置", "Open System Settings")) {
                        close()
                        SystemSettings.open(StartPermissions.settingsURL(for: .accessibility))
                        AccessibilityStepsPanel.show()
                        InputSourceAfterPassword.keepOurs()
                    }
                }
            }
            .controlSize(.large)
        }
        .keyboardLockCard()
    }
}

private extension View {
    func keyboardLockCard() -> some View { modifier(KeyboardLockGlass()) }
}

private struct KeyboardLockGlass: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    private static let width: CGFloat = 348

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: FloatingPanelView.cornerRadius, style: .continuous)
        content
            .padding(.horizontal, 24).padding(.vertical, 26)
            .frame(width: Self.width)
            .background { ground }
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(CandidateView.increasesContrast ? 0.4 : 0.12), lineWidth: 0.75))
            .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var ground: some View {
        if CandidateView.seesThrough {
            GlassView(cornerRadius: FloatingPanelView.cornerRadius)
            if let tint = CandidateView.glassGround(dark: scheme == .dark) { Color(nsColor: tint) }
        } else {
            Color(nsColor: CandidateView.background)
        }
    }
}

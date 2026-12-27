import AllInOneIMEText
import AppKit

let inputMethodID = "com.allinoneime.inputmethod.AllInOneIME"
let home = FileManager.default.homeDirectoryForCurrentUser
let installed: URL? = {
    let folder = home.appendingPathComponent("Library/Input Methods", isDirectory: true)
    let apps = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { app in
        app.pathExtension == "app"
            && NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))?["CFBundleIdentifier"] as? String
                == inputMethodID
    }
    return apps.min {
        ($0.lastPathComponent != "AllInOneIME Input.app" ? 1 : 0, $0.lastPathComponent)
            < ($1.lastPathComponent != "AllInOneIME Input.app" ? 1 : 0, $1.lastPathComponent)
    }
}()

let language = InterfaceLanguage.current(setting: ConfigFile.uiLanguage())

func tr(_ zh: UIString, _ en: UIString) -> String { InterfaceText.text(zh, en, language: language, app: .main) }

func fail(_ message: String) -> Never {
    let alert = NSAlert()
    alert.messageText = tr("打不开 AllInOneIME 设置", "Can't open AllInOneIME Settings")
    alert.informativeText = message
    alert.runModal()
    exit(1)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

let url = installed ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: inputMethodID)
guard let url else {
    fail(
        tr(
            "没有找到 AllInOneIME 输入法（在 ~/Library/Input Methods 里），请先安装。",
            "The AllInOneIME input method isn't installed (in ~/Library/Input Methods)."))
}

let start = CommandLine.arguments.contains("--start")
let configuration = NSWorkspace.OpenConfiguration()
configuration.arguments = [start ? "--start" : "--settings"]
configuration.activates = true
NSApp.yieldActivation(toApplicationWithBundleIdentifier: inputMethodID)
if start {
    DistributedNotificationCenter.default().postNotificationName(
        Notification.Name("com.allinoneime.inputmethod.showStart"),
        object: nil, userInfo: nil, deliverImmediately: true)
}
NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
    DispatchQueue.main.async {
        if let error { fail(error.localizedDescription) }
        exit(0)
    }
}
app.run()

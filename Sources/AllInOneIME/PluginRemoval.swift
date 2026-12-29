import AllInOneIMECore
import SwiftUI

struct PluginRemovalNote: View {
    let name: String
    let folder: URL

    var body: some View {
        let folder = ExtensionStore.abbreviated(folder.path)
        Text(tr("\(name)：它的文件夹（\(folder)）会移到废纸篓，还可以从那里放回来。",
                "\(name): its folder (\(folder)) goes to the Trash, so you can still put it back."))
    }
}

struct AskBeforeUnloadedGoes: ViewModifier {
    @ObservedObject var model: SettingsModel
    @Binding var removing: PluginStore.Skipped?

    func body(content: Content) -> some View {
        content.background {
            Color.clear.confirmationDialog(tr("移除这个插件？", "Remove this plugin?"),
                                           isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
                Button(tr("移除", "Remove"), role: .destructive) {
                    if let removing { model.uninstall(removing) }
                    removing = nil
                }
            } message: {
                if let removing { PluginRemovalNote(name: removing.folder, folder: model.pluginsFolder.appendingPathComponent(removing.folder)) }
            }
        }
    }
}

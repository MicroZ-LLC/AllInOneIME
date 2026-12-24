import AllInOneIMECore

extension AllInOneIMEInputController {
    @MainActor var preedit: String { panelModel().input.map { $0.prompt + $0.text } ?? "" }
}

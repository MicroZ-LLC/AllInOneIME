import ApplicationServices
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMEMac
import AllInOneIMETestSupport

/// What the reader of the window in front keeps of what Accessibility tells (`FrontWindowNodes`): never a password
/// field's value, nor anything in one, whichever way the app marks it; the text of the rest, as the core renders it.
struct FrontWindowNodesTests {
    let window = CGRect(x: 0, y: 0, width: 800, height: 600)

    func attributes(_ role: String, subrole: String? = nil, value: String? = nil, title: String? = nil,
                    visible: String? = nil, y: CGFloat = 10) -> [String: Any] {
        var attributes: [String: Any] = [kAXRoleAttribute: role, FrontWindowNodes.frame: CGRect(x: 10, y: y, width: 300, height: 20)]
        if let subrole { attributes[kAXSubroleAttribute] = subrole }
        if let value { attributes[kAXValueAttribute] = value }
        if let title { attributes[kAXTitleAttribute] = title }
        if let visible { attributes[FrontWindowNodes.visibleText] = visible }
        return attributes
    }

    @Test func aPasswordFieldsValueIsNeverKept() {
        let bySubrole = FrontWindowNodes.node(attributes(kAXTextFieldRole, subrole: kAXSecureTextFieldSubrole, value: "hunter2",
                                                         visible: "hunter2"))
        let byRole = FrontWindowNodes.node(attributes("AXSecureTextField", value: "hunter3"))
        for node in [bySubrole, byRole] {
            #expect(node.value == nil && node.isPassword)
            #expect(!FrontWindowNodes.goesInto(node))
        }
        #expect(FrontWindowNodes.isPassword(attributes("AXSecureTextField")))
        #expect(!FrontWindowNodes.isPassword(attributes(kAXTextFieldRole, value: "hello")))
    }

    @Test func theTreeAsReadHasNoPasswordInIt() {
        var root = FrontWindowNodes.node([kAXRoleAttribute: kAXWindowRole, FrontWindowNodes.frame: window])
        var secure = FrontWindowNodes.node(attributes(kAXTextFieldRole, subrole: kAXSecureTextFieldSubrole, value: "hunter2", y: 40))
        // Whatever a shell put in it, the core renders nothing of it either.
        secure.children = [FrontWindowNodes.node(attributes(kAXStaticTextRole, value: "hunter2", y: 40))]
        root.children = [
            FrontWindowNodes.node(attributes(kAXStaticTextRole, value: "Sign in", y: 10)),
            secure,
            FrontWindowNodes.node(attributes(kAXTextAreaRole, value: "all of the document", visible: "what shows", y: 80)),
            FrontWindowNodes.node(attributes(kAXButtonRole, title: "Cancel", y: 120)),
        ]
        let lines = FrontContext.windowLines(root, viewport: window)
        #expect(lines == ["Sign in", "what shows"])
        #expect(!lines.joined(separator: "\n").contains("hunter2"))
    }

    @Test func whatIsReadIntoAndWhatIsNot() {
        #expect(FrontWindowNodes.goesInto(FrontWindowNodes.node(attributes(kAXGroupRole))))
        #expect(!FrontWindowNodes.goesInto(FrontWindowNodes.node(attributes(kAXMenuBarRole))))
        #expect(!FrontWindowNodes.goesInto(FrontWindowNodes.node(attributes(kAXToolbarRole))))
        #expect(!FrontWindowNodes.goesInto(FrontWindowNodes.node(attributes(kAXTextFieldRole, value: "typed"))))
        #expect(FrontWindowNodes.node(attributes(kAXStaticTextRole, title: "Heading")).value == "Heading")
        #expect(FrontWindowNodes.node(attributes(kAXGroupRole, value: "not words")).value == nil)
    }

    @Test func aPlainTextFilesFirstCharactersOnly() throws {
        let folder = TestScratch.temporary("FrontWindowNodesTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let notes = folder.appendingPathComponent("notes.txt"), long = folder.appendingPathComponent("long.md")
        let image = folder.appendingPathComponent("photo.png"), binary = folder.appendingPathComponent("data.txt")
        try Data("买菜\nmilk".utf8).write(to: notes)
        try Data(String(repeating: "长", count: 9000).utf8).write(to: long)
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: image)
        try Data([0x66, 0xFF, 0xFE, 0x66]).write(to: binary)
        #expect(FrontWindowNodes.plainText(notes, limit: 100) == "买菜\nmilk")
        #expect(FrontWindowNodes.plainText(long, limit: 4000) == String(repeating: "长", count: 4000))
        #expect(FrontWindowNodes.plainText(image, limit: 100) == nil)
        #expect(FrontWindowNodes.plainText(binary, limit: 100) == nil)
    }

    /// A named pipe called ".txt" is no file to read: its open would wait for a writer, forever.
    @Test func aNamedPipeIsNeverOpened() throws {
        let folder = TestScratch.temporary("FrontWindowNodesTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let pipe = folder.appendingPathComponent("pipe.txt"), subfolder = folder.appendingPathComponent("notes.txt")
        #expect(mkfifo(pipe.path, 0o600) == 0)
        try FileManager.default.createDirectory(at: subfolder, withIntermediateDirectories: true)
        #expect(FrontWindowNodes.plainText(pipe, limit: 100) == nil)
        #expect(FrontWindowNodes.plainText(subfolder, limit: 100) == nil)
    }
}

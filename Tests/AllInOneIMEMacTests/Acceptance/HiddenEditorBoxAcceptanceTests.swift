import Testing

@Suite(.serialized)
struct HiddenEditorBoxAcceptanceTests {
    private func told(of box: String) throws -> (empty: String, all: String) {
        let report = try WebViewApps079SelectionChild.run("hidden:\(box)")
        return (try #require(report["empty"]), "\(report)")
    }

    @Test(arguments: ["native", "page"])
    func c_anOrdinaryEmptyBoxIsStillToldEmpty(box: String) throws {
        let told = try told(of: box)
        #expect(told.empty == "true", "\(told.all)")
    }

    @Test func c_aBoxWithTextIsToldNotEmpty() throws {
        let told = try told(of: "typed-in")
        #expect(told.empty == "false", "\(told.all)")
    }

    @Test(arguments: ["editor", "editor-with-more-classes", "editor-of-one-point", "editor-with-a-blank"])
    func c_ofAnEditorThatHidesItsTextNothingIsTold(box: String) throws {
        let told = try told(of: box)
        #expect(told.empty == "nothing", "\(told.all)")
    }

    @Test(arguments: ["editor-caret-further-on"])
    func c_anEditorThatHidesItsTextIsNeverToldEmpty(box: String) throws {
        let told = try told(of: box)
        #expect(told.empty != "true", "\(told.all)")
    }

    @Test func c_anEditorWhoseClassesAreNotToldInTimeIsNotToldEmpty() throws {
        let told = try told(of: "editor-classes-not-told")
        #expect(told.empty != "true", "\(told.all)")
    }
}

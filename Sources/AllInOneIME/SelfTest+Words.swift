import AllInOneIMECore

extension SelfTest {
    static func pick(_ pinyin: String, _ c: AllInOneIMEInputController, _ client: FakeTextClient) {
        type(pinyin, c, client)
        if !pinyin.isEmpty { _ = space(c, client) }
    }
}

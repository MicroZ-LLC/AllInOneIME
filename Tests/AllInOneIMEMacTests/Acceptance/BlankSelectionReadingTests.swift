import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Testing

@MainActor
struct BlankSelectionReadingTests {
    nonisolated static let profiles = HostProfile.allCases.filter { $0 != .tellsnothing }

    func reading(_ client: ProfiledTextClient) -> FieldReading {
        FieldReading(isTerminal: { _ in false }, secureInputActive: { false },
                     chromiumApp: { [profile = client.profile] _ in profile.isChromium })
    }

    func field(_ profile: HostProfile, selecting text: String) -> ProfiledTextClient {
        ProfiledTextClient(profile, text: text, selection: NSRange(location: 0, length: (text as NSString).length))
    }

    @Test(arguments: profiles, ["\n", " ", " \n\t"])
    func aBlankSelectionIsNotRead(_ profile: HostProfile, _ blank: String) {
        let client = field(profile, selecting: blank)
        let length = (blank as NSString).length
        #expect(client.selectedRange() == NSRange(location: 0, length: length), "the field tells it selected")
        let read = FieldReading.selection(in: client)
        #expect(read == nil, "\(String(reflecting: blank)) read as \(String(reflecting: read?.text))")
        let context = reading(client).context(in: client) { _ in [.selection] }
        #expect(context.read.contains(.selection))
        #expect(context.selection == nil, "told the session: \(String(reflecting: context.selection?.text))")
    }

    @Test(arguments: profiles, ["a", " a "])
    func aSelectionWithTextIsReadAsBefore(_ profile: HostProfile, _ text: String) {
        let client = field(profile, selecting: text)
        let length = (text as NSString).length
        let read = FieldReading.selection(in: client)
        #expect(read?.text == text && read?.range == NSRange(location: 0, length: length),
                "\(String(reflecting: read?.text))")
        let context = reading(client).context(in: client) { _ in [.selection] }
        #expect(context.selection == Composer.Selection(text: text, range: 0..<length))
    }
}

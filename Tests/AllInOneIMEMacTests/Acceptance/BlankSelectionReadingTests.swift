import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Testing

/// A selection of nothing but spaces, tabs and line breaks is no selection when the input method reads the field with a
/// key (the text input protocol: `FieldReading.selection`, and what `FieldReading.context` tells the session), in every
/// kind of field that tells its selection. Slack's empty message field (Electron) tells "\n", all of it selected (seen on
/// a real Mac), and the magic key took that line break for a selection. One with anything else in it is read as before,
/// its spaces too.
@MainActor
struct BlankSelectionReadingTests {
    /// The fields that tell their selection (a terminal or WeChat tells none).
    nonisolated static let profiles = HostProfile.allCases.filter { $0 != .tellsnothing }

    /// How the input method reads a field, with nothing of its process's to tell (no secure input, no Accessibility).
    func reading(_ client: ProfiledTextClient) -> FieldReading {
        FieldReading(isTerminal: { _ in false }, secureInputActive: { false },
                     chromiumApp: { [profile = client.profile] _ in profile.isChromium })
    }

    /// A field of `profile` whose text is `text`, all of it selected.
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

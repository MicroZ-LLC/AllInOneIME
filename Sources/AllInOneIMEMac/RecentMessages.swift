import AllInOneIMECore
import Foundation

public enum RecentMessages {
    public static func read<Tree: AccessibilityTree>(_ tree: Tree, app: String, focused: () -> Tree.Element?,
                                                     refused: () -> Bool) -> [ChatTranscript.Message] {
        guard !refused(), let field = focused() else { return [] }
        var walk = ConversationWalk(tree: tree, characters: Autocomplete.messagesRead)
        walk.tellsSides = ConversationRows.isBubbleChat(app)
        walk.looksForName = false
        walk.isMessageRow = ConversationRows.messageRow(in: app)
        walk.catalystList = CatalystChatList.list(in: app)
        let messages = walk.lastMessages(above: field)
        guard !refused() else { return [] }
        if walk.endedByTime { fieldLog.notice("recent messages: the time ended the read") }
        guard !messages.isEmpty, let now = focused(), tree.same(now, field) else { return [] }
        return messages
    }
}

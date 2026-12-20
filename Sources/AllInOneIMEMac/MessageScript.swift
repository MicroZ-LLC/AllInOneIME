import Foundation

public enum MessageScript {
    public static let iMessage = """
        on run argv
        	set theHandle to item 1 of argv
        	set theText to item 2 of argv
        	tell application "Messages"
        		try
        			set theAccount to 1st account whose service type = iMessage
        		on error
        			set theAccount to 1st account whose service type = SMS
        		end try
        		send theText to participant theHandle of theAccount
        	end tell
        end run

        """

    public static func osascriptArguments(handle: String, text: String) -> [String] {
        ["-", handle, text]
    }
}

import Foundation

extension ClaudeSession {
    /// The CLAUDE.md written into the session's folder when it has none (the user may edit it). Web search isn't
    /// promised: on Amazon Bedrock Claude Code offers WebFetch only. Every request the session takes has it, the writing
    /// tasks too (`Converter.sessionStream`): the versions to insert an @question offers are asked for with each question
    /// instead (`message(_:guide:)`, `Prompt.draftsRule`).
    public static let instructions = """
        You are the assistant inside an input method. Answer short, ready to paste, in the language of the question.
        Earlier messages in this session are earlier questions from the same user.
        Write plain text: your answer is inserted at the user's cursor as it is, so no Markdown (no headings, bold, tables \
        or code fences) and no preamble. When a question needs current facts, you may read web pages, or search the web \
        when you have a tool for it; without one, answer from what you know and say it may be out of date.

        """

    /// Earlier CLAUDE.md texts written as `instructions`: a folder still holding one as written gets the new one.
    static let earlierInstructions = ["""
        You are the assistant inside an input method. Answer short, ready to paste, in the language of the question.
        Earlier messages in this session are earlier questions from the same user.
        Write plain text: your answer is inserted at the user's cursor as it is, so no Markdown (no headings, bold, tables \
        or code fences) and no preamble. When a question needs current facts, you may search the web (WebSearch, WebFetch).

        """]
}

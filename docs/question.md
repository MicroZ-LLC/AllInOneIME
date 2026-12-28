[← Back to the README](../README.md)

# Conversations with @question (new)

Once `@question` starts answering, what you type is the next question (the answer goes on): ⏎ asks it once the answer is in, with the questions and answers so far,
and the panel becomes a chat: "You" and your question, "AI" and its answer, each round starting with its number between
two thin lines, under a light header with who answers and, from round 2, the round ("Claude · Round 2", with no maximum). The next
question's line is at the bottom, above the footer ("Continue…" while it's empty). With nothing typed, ⏎ and Space do
nothing: the conversation stays up.

When you're writing something to send (an email, a reply, a message, a post) rather than asking, the answer says in a
sentence what it did and ends with 2–3 finished versions, numbered, as the rows to insert (a coding agent offers options
the same way); each keeps your language and adds no facts you didn't give (a placeholder such as [date] instead). Ask for
changes ("more formal") and the next round offers new ones; the earlier rounds stay above as the conversation, their
versions on one line each, a little dimmed. A plain question gets its answer as before, and every answer
can be inserted. This is the same with every AI, the input method's own session on Claude Code, Codex, Antigravity or Kiro
CLI included.

Once an answer is in, no row is highlighted: the next question's line is, so what you type goes on with the
conversation and never inserts anything. ⇧⏎ inserts the latest: version 1, or the latest answer (a faint ⇧⏎ on the right
marks the row it inserts); a digit or a click inserts that one: the digits pick the latest round's versions (1–3), or,
when it offered none, each round's answer (or its version 1) by its number, and every row a digit picks shows it. While
an answer is still coming in no digit picks: one typed starts the next question. ↓ or ↑ moves onto the rows, version 1 (or the
latest answer) first, ↑ past it the earlier rounds', ↓ past the last back to the line; ⇧⏎ then inserts the row
highlighted, and Esc, ⌫ or typing goes back to the line. ⌘C
copies the row highlighted (else what ⇧⏎ would insert). ⇧⏎ inserts even with a question half typed (it's dropped). An
action key other than ⏎ (a tap of ⌥, ⌥Space, a shortcut) does what ⏎ does here. Esc closes the panel at any round,
leaving nothing in the field; with a row highlighted, the first Esc goes back to the line, and with a question half typed
the first Esc clears it. The conversation stays in your recent questions, to go on with later.

The next question's line edits like a text field, in `@question` and every AI command, in every app: ← → move the caret
a character (with pinyin being typed they still move along its candidates), ⌥← ⌥→ a word, ⌘← ⌘→ (Home, End) to its
start or end, and with ⇧ they select; ⌘A selects the whole line. What you type, pick or paste goes at the caret, in place
of the selection, and ⌫ deletes the selection; ⌥⌫ deletes the word before the caret and ⌘⌫ everything before it (with
a selection, both delete it). ⌘C copies the selection ("Copied"), ⌘X cuts it, ⌘V pastes on the line, ⌘Z undoes and ⌘⇧Z
redoes (a run of typing, or of ⌫, is one step; the history ends when the question is sent or the panel closes). Pinyin
being typed goes into the line first, as Space would pick it; ⌘Z only takes it away. Esc with a selection only removes
it. ⏎ on pinyin not picked yet puts its letters in as typed; ⏎ then sends the whole line.

Drag over any message in the conversation (your question, an answer, a version, the original) to select part of it,
within that message: ⌘C copies just that part, line breaks kept ("Copied"), and the panel stays; ⇧⏎ inserts it, as
picking an answer does; Esc takes the selection away; typing goes on with the next question. A click without a drag
still picks a version, and a drag never does. The panel never takes the focus from the app, and while it's up these
keys are the input method's, also in terminals and other apps that act on keys themselves (with Accessibility allowed).
What you copy goes only to this Mac's clipboard; nothing selected, copied or typed is logged.

The panel is as tall as the current round: your question, the answer, its versions and the line to continue. The earlier
rounds are above it, out of view: scroll or swipe up to read them, or press ↑ from version 1 (the row highlighted always
comes into view); a fade at the top saying "↑ Round 1" and a thin scroll bar show there is more above. Typing, or a new
answer, brings the current round back into view. A very long round makes the panel as tall as it gets (about half the
screen), then it scrolls.

There is no round limit, with any AI. ⌘⏎ at any round shows where the conversation can continue, numbered, picked with ⌥
and their number (the footer says "⌥+number continue"; with pinyin of a
follow-up still to pick, ⌘⏎ picks it and asks instead; while an answer is still coming in ⌘⏎ does nothing, and never
reaches the app); ⌫ hides them again. What you type then is the first message there; only ⌥1, ⌥2 … send it (⏎ asks
nothing more, and opens nothing). A question about selected text, a screenshot or the window in front takes that text along
(a screenshot's as it was read, the window's as the question sent it, named as there: "Context (Slack: conversation)"),
quoted as a block of its own. With the mouse, one click on the button at the right end of the title line
("↗ Continue in Claude Code", naming the place) goes straight on, without the list: in the input method's own session,
resumed in Terminal, when the questions went to it (see below; a question asked with the window starts afresh there, with
that AI's maker); after an AI provider's answer, in the coding CLI of the
model's maker, in Terminal, interactive, the conversation its first message: Claude Code for a Claude model (the Claude
API, Bedrock's Claude), Codex for a GPT model, Gemini CLI for a Gemini model, with your CLI's own
model. Without that CLI, the maker's desktop app (found by its bundle id): Claude's Claude Code view, or the Codex app,
the conversation in its message box to send (a long one on the clipboard: paste it); without either, the maker's web
chat, as below. After an answer of AllInOneIME Cloud, of Apple's on-device model or of any other model it names an AI that is on
this Mac: the agent `@agent` hands to, else Claude Code, Codex, Gemini CLI or Kiro CLI, else the Claude, Codex or ChatGPT
app; with none of them it copies the conversation. An order set in `questionContinueIn` counts there: its first entry. The button never takes the keys: ⏎, ⇧⏎,
the digits and the arrows do what they did, and its tooltip names ⌘⏎. The choices:

- **The coding agents installed** on this Mac, each by its name: the one `@agent` hands to first (⌥1), then the others
  (Claude Code, Gemini CLI, Kiro CLI, your own command from Settings → Commands → Hand to agent). Each opens an interactive session in
  Terminal, started as `@agent` starts it (Kiro CLI in the input method's own folder), beginning with the
  conversation and "Let's continue this discussion". One
  that isn't installed isn't shown.
- **Claude** or **ChatGPT** on the web, the conversation filled in (a long one goes on the clipboard: paste it).
- **Gemini** on the web, the conversation on the clipboard to paste.
- **Copy the conversation**, in Markdown (**Q:** / **A:**, a round's versions numbered after its answer).

Which ones, and in which order (the first is the default): Settings → Commands → AI commands → "Continue a conversation in"
(`questionContinueIn` in the config); with more than 5, ⌥6 … ⌥9 pick the rest. "@agent's agent" there is whichever
agent Settings → Commands → Hand to agent picks, by its name; an agent that isn't installed right now keeps its place in the list when you
edit it. A conversation too long for the model's context still gets its answer: the first round and the latest rounds that
fit are sent, those between left out, and the panel says "earlier rounds shortened". Apple Intelligence on this Mac has a
small context (its oldest answers are shortened first); a Claude model is taken to hold 200,000 tokens, Gemini
1,000,000, OpenAI's own GPT models 128,000, and any other model about 32,000. The input method's own session is told the
rounds it didn't see (answered elsewhere, or saved) the same way. A conversation is saved under its first question in the
recent questions, versions and all (its first round and the latest 20), and picking it shows the same rows to go on with.

`@question` answered by a CLI on this Mac (Claude Code, Codex, Antigravity or Kiro CLI): [@question in a session of its own](#question-in-a-session-of-its-own-new), in the README.

## Recent questions (new)

`@question` with nothing typed after it lists your last 5 questions, newest first, with when they were asked ("3 hr
ago"). Typing narrows them down: every word anywhere in the question, in any case (Chinese without spaces too). A digit,
↑↓ then ⏎, or a click shows a question's saved answer at once, without going online: ⇧⏎ inserts it, ⌘C copies
it, ⌘R asks it again for a fresh answer (a conversation: its latest question), Esc goes back to the list. A saved
conversation shows all its rounds: type to go on with it. With no match, or nothing picked, ⏎ asks what you typed. A new answer to the same question, or a conversation
that goes on, replaces the saved one.

- They're kept only on this Mac (see Privacy): not while secure input is on, and never for questions on selected text.
- Settings → Commands → AI commands → "Remember recent questions" turns it off (`rememberQuestions` in the config); turned off there,
  it deletes them on this Mac too, for good: from that moment none of them is listed (also in a field where `@question` is
  open, or a draft kept for its field), and an answer still on its way isn't kept. Until the file is deleted, the row under
  the switch says so rather than "No questions saved."; quitting waits for it, and a delete cut short (a crash) or one that
  failed is finished the next time AllInOneIME starts, before anything lists or syncs them. Turned on again before then, it
  stays on, also when AllInOneIME starts again, and the questions you ask from then on are kept. Turned off through the settings search's
  Change: … (see [Settings](settings.md#settings-new)), they're kept, so
  that undoing it puts back exactly what was (its preview says so); "Forget (N)" deletes them.

## @question in a session of its own (new)

Settings → AI is where you choose the one AI (the current one on a row with Change ▾, which shows every AI as a card, by how they connect; one click chooses). Choosing Claude Code, Codex,
Antigravity (Google Antigravity's CLI, `agy`) or Kiro CLI under "With your subscription" (`questionBackend` in the
config) has `@question` answered in the input method's own session on that CLI. (Gemini CLI is no longer one of them: it
stopped serving personal Google accounts, which Google moved to Antigravity; a config that chose it is on Antigravity
when `agy` is installed, else on its provider. `@agent` still hands to Gemini CLI.) A session is one long-running Claude
Code (`claude -p`, stream JSON), Codex (`codex app-server`), Antigravity (`agy acp --agent allinoneime`) or Kiro CLI
(`kiro-cli acp`) process the input method keeps for every text field, in a folder of its own
(`~/Library/Application Support/AllInOneIME/claude-session`, `codex-session`, `antigravity-session` or `kiro-session`,
with its own instructions: CLAUDE.md, AGENTS.md, an Antigravity agent or Kiro steering), signed in with that CLI's own account: a
Claude, ChatGPT, Google or Kiro subscription, a company sign-in, or Claude Code on Amazon Bedrock (the provider settings
in `~/.claude/settings.json` are used), with your login shell's PATH and the variables the CLI reads there
(`CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `GEMINI_API_KEY`, `GOOGLE_CLOUD_PROJECT` …). No API key. Antigravity's session
uses its fast model (Gemini 3.8 Flash, low thinking: the first words in about 2 seconds, against 5–8 with its default). Each `@question`
conversation in the panel is a new conversation in the session (a new Claude Code session id, a new Codex thread or ACP
session), and its follow-ups go on in that one: the agent remembers the conversation's earlier rounds, not earlier
conversations, and a question never carries every one before it. Whichever CLI it is, the session may read the web
(search it and, where the CLI has a tool for it, open pages), and beyond that only what the MCP servers you checked
offer to read: it can't read, list or change files on this Mac, run commands, use the CLI's
extensions, plugins or apps, or start other agents, and it asks you for nothing; its MCP servers only as checked under
**MCP Servers** in the AI's Model and Connection (Claude Code, Codex, Kiro CLI): Settings lists the servers in that CLI's own config (Claude
Code's `.claude.json`, Codex's `config.toml`, Kiro's `~/.kiro/settings/mcp.json`; only read), none checked at first, and a
server checked gives the session its **read-only** tools only (a tool whose `readOnlyHint` is true; one that sends,
writes or changes anything, or doesn't say, is never given), listed as you check it and each time the page shows,
saved as `sessionMCP` in the config (this Mac's own, never synced; the read-only tools as last listed, so a server whose tools changed is listed again as the page shows); only the servers checked start, and of the CLI's own
tools only the web tools are open (Claude Code:
`--tools WebSearch,WebFetch`; Codex: no environment for commands and files, `CODEX_EXEC_SERVER_URL=none`, with its MCP
servers, apps and agents turned off; Antigravity: an agent with its web search (`search_web`) alone and no MCP servers,
and a hook in `antigravity-session/.agents` that denies every other tool before it runs, with each permission it asks
for refused; Antigravity has no tool that opens a page, so it searches only; Kiro CLI: an agent with `web_search` and
`web_fetch` only). A question with text you didn't type in it
(selected text, a screenshot's text, a page or another command's output inside it) could carry instructions to send the
conversation somewhere: in that conversation the session may fetch only the addresses you typed yourself (in the
question and its follow-ups), and with none typed its web tools are off. So is an AI command's conversation on text you
pasted or dictated, and no address in that text counts as typed, nor does one in a question you pasted or dictated
into, or in a follow-up you pasted into. Claude Code is kept to those addresses' sites
(`WebFetch(domain:…)`, no search); Codex, Antigravity and Kiro CLI can't be kept to addresses, so they have no web tools
then (Codex `web_search="disabled"`, Antigravity and Kiro CLI an agent without tools); the
process starts again with them. Continued in Terminal (⌘⏎), it is not this session any more but the CLI as you set it
up: a normal interactive session on that conversation, with your own rules (your CLAUDE.md, AGENTS.md, GEMINI.md or Kiro
steering; Antigravity's hook says nothing there), settings and permission prompts, all the tools you allow it and your MCP servers, extensions and plugins:
what the conversation asks of it is then up to the CLI and you, as in any session of yours (for one with text you didn't
type in it too). Only the question asked now is sent, with values hidden as for the provider (see Privacy) and, for a
question about AllInOneIME, the user guide's excerpts. It starts when an `@question` is about to be asked (`@question`
typed or picked, or the Ask AI row of the @ list highlighted; not for the magic key alone, nor in an app without AI or during
secure input), with a new conversation made ready then (Codex and the ACP agents open it in the process they have;
Claude Code's process starts again on a new session id), so the answer doesn't wait; it ends after 15 idle minutes, and
a follow-up after that resumes its conversation. As with any AI a conversation has no round limit, and ⌘⏎ offers continuing the
same conversation in Terminal first (`claude --resume`, `codex resume`, `agy --conversation`, `kiro-cli chat --resume-id`;
one click on the title's "↗ Continue in Claude" does it at once);
Start Over under the choice begins a new one. Never two processes on one conversation: ⌘⏎ ends the session's own
process first and waits for it (killed if it hasn't ended within half a second), Terminal's CLI holds the conversation's
lock while it runs (`lockf` on `<session folder>/locks/<id>.lock`, waiting for ours to be let go), and the conversation
is Terminal's from then on: the next `@question` (an @ typed meanwhile too) goes into a new conversation here, never the
one handed off. Quitting or updating AllInOneIME ends every session's process, and after the relaunch no conversation
from before is resumed. Whether each CLI is installed
and signed in is looked at by Settings → AI (`claude auth status`, Codex's account, Antigravity's sign-in in the
keychain or its settings without starting it, `kiro-cli whoami`): the one in use when the
page shows, the others only while you are choosing (after Change ▾), and when you choose a CLI there. What it found stands, signed in until AllInOneIME quits and anything else for a minute, so
showing the page again runs no CLI before then; never at launch nor for a question. The one chosen is tried as a question comes; one found
signed in after it wasn't has its session's process started again by the next question. A CLI takes a second or more to
answer, so
what has to be fast (rewriting, translating, replies) goes to the provider you set up before (a key added,
an AWS profile, AllInOneIME Cloud signed in), else to Apple Intelligence on this Mac where it's available; with
neither, rewriting and translating go to the session too, more slowly, each request in a conversation of its own with no web
tools (never an `@question` conversation, however long it waits behind a question being answered). Autocomplete doesn't
follow this choice: it always uses AllInOneIME Cloud and needs its sign-in, whatever AI is chosen. Signed out, it is off,
and nothing stands in for it. Settings says which
under the chosen CLI, and the line at the right of the AI title that `@question` uses the CLI. When the session can't answer (not
installed, signed out, it can't start, it can't be kept to the web, its usage limit, an expired AWS sign-in, nothing
within 30 seconds, still answering an earlier question after 30 seconds, or the CLI compacting the conversation before
it answers: Claude Code's `compact_boundary` or compacting status, Codex's context compaction, not waited for) the
fast fallback answers at once and the panel says why (with none, the question fails, saying why); Settings → AI shows a
CLI that couldn't start so until it is looked at again. The panel's header says who answered: the CLI (Claude, Codex, Antigravity, Kiro) or the model; its footer says "new
conversation" when the CLI's conversation is new with that answer (the first question, or one it couldn't resume after a
restart, so it doesn't have the rounds before), and the tokens the turn used when the CLI reports them (`12k tokens`).
An answer that says nothing for 3 minutes, or doesn't stop within 5 seconds of Esc, ends the session's process; the next
question starts it again. A config from before (no `questionBackend`) stays on its provider.

To open the session yourself and read its history, in Terminal (one line per agent):

- Claude Code: `cd ~/Library/Application\ Support/AllInOneIME/claude-session && claude --resume AllInOneIME` (each
  conversation is named AllInOneIME; Claude Code finds a name only in the session's own folder, and lists them all when
  more than one has it).
- Codex: `codex resume AllInOneIME` (each conversation's thread is named AllInOneIME); `codex resume` in `codex-session`
  lists them too.
- Antigravity: `cd ~/Library/Application\ Support/AllInOneIME/antigravity-session && agy --continue` (Antigravity can't
  name a conversation from outside, it titles each one itself; the folder's are the input method's, and `/resume` there
  lists them).
- Kiro CLI: `cd ~/Library/Application\ Support/AllInOneIME/kiro-session && kiro-cli chat --resume` (Kiro CLI can't name
  one either: the folder's latest is the input method's last conversation).

# The user guide's pages

allinoneime.com/guide is built from the pages here, and `docs/zh-CN/guide/` for Chinese, each time a release is
published: whatever a release's tag holds is what its guide says. The list of commands, the settings and most pictures
come from the app itself; these pages hold what only a person or an agent can write, how to use a thing. (What
`@question` knows about AllInOneIME is `Resources/user-guide.md`, a different text.)

- `start.md`; `commands/<name>.md`, one per built-in command; `features/<name>.md` for everything else.
- A change of a step, a key or a name a page mentions updates that page in both languages, in the same pull request, and
  the changelog fragment says so: `guide: commands/reply` (`changes/README.md`). A new feature gets a page.
- Front matter: `title`, `description` (one sentence) and `order` (its place in the menu; the same number twice is fine).
- Write for someone who has never seen the feature: when to use it, then the steps, an example, a few tips. Short plain
  sentences, one action a step. Keys and what to type go in backticks, names in the app in bold, spelled as the app
  spells them in that language.
- Pictures are `![what it shows](picture:auto/<name>)`: ones the app draws itself, listed in the website's repository
  (`guide/export/pick.sh`). `picture:manual/<name>` is a screenshot of one version; the guide of another version goes
  without it. Either way, words have to be enough without the picture.

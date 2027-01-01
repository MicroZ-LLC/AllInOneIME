[← Back to the README](../README.md)

# Installation details

Running it needs macOS 14 or later. The installer is universal: it works on Macs with
Apple silicon and Intel. So far it has only been tested on macOS 27 on Apple silicon (the Intel build only through its self-test under Rosetta).

1. Download `AllInOneIME-<version>.dmg` from [Releases](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest) or [allinoneime.com](https://allinoneime.com/download) (nowhere else) and open it.
2. Double-click "Install AllInOneIME" in it and click Install. The input method goes into `~/Library/Input Methods`
   and "AllInOneIME Settings" into `~/Applications`. For this user only; no administrator password needed.
3. The installer is signed with a Developer ID and notarized by Apple, so the first time macOS only asks whether to open
   an app downloaded from the internet: click Open. (Versions before 0.6.3 weren't notarized: each had to be allowed
   once in System Settings → Privacy & Security → Open Anyway.)

Then add it to your input sources once yourself (macOS lets only you add an input method; on a fresh install the
installer's last dialog says where, and the start's first step shows this step, with a button that opens Keyboard
settings): System Settings → Keyboard → Text Input → Input Sources → Edit… → + (bottom left) → English → AllInOneIME (it
types pinyin too once you add Chinese on Settings → Typing).
After that, choose it in the Input menu in the menu bar; Ctrl+Space goes between the two input sources you used last
(the 🌐 key switches only if "Press 🌐 key to" is set to "Change Input Source" in System Settings → Keyboard). An update, or installing again, keeps it in your input sources.

On a fresh install, the installer's only last button, Get Started, opens a short start, once: if the Mac doesn't tell how you
type Chinese, choose that first (or "I don't type Chinese"); add AllInOneIME to your input
sources (it then comes back to the front and switches to AllInOneIME by itself; if it was added already, click Switch
Now), allow what it needs
(Permissions: Accessibility, required, and Notifications, optional, each with a green checkmark once allowed or a
button that asks macOS or opens its pane in System Settings; since macOS 27.3 the pane is called System & App Protection Override
and takes more clicks, which stay listed at the left of the screen; Continue goes on), connect an AI (sign in to
AllInOneIME Cloud with your email, or Later; Use My Own AI… opens Settings → AI, and once the AI chosen there can answer
it goes on by itself), then try one @ in a field there: after the magic key (at the start of a line) you type anything and pick what to do (a
sum, a time, an app as examples; without Accessibility, which typing them for you needs, an example is only put in the
field, and you type the magic key yourself). Done, Skip or closing it ends it for good. An update opens Settings.

If Ctrl+Space only goes between two other input sources, choose AllInOneIME in the Input menu once. If it isn't in that menu, or it switches back to U.S. after a while, run the installer again: it adds AllInOneIME back to your input sources.

Updating: AllInOneIME looks for a new version once a day, in the background, and installs it by itself: it downloads it,
checks it against the update information signed with AllInOneIME's release key, and installs it and restarts the input
method while you aren't typing: no key typed for 10 minutes, nothing being composed, no draft or panel open, no answer,
agent task or voice recording running, and the settings window closed. The input method's panel tells you so once, at least
a day before the first such install, and one line after each says it updated itself. Your settings, language packs, learned
words and extensions stay, and if anything goes wrong the version you had is put back; a failed install is tried again at
most once a day, three times. A copy that the installer didn't put in the usual place never updates itself. A release may
reach some Macs before others.

To install one right away: Settings → General → Software Update → Check for Updates, then "Update to <version>". To stop updates installing by
themselves, turn off "Install updates automatically" under General → Software Update: then a new version is installed only when you click, and
a macOS notification reminds you when it's found, again after 3 days, then weekly, until you update or click **Don't Show
Again** (back on with Restore Default on its row under General). **Update** in the notification installs it as General does, and
clicking the notification opens General. It's never a window, so a key you are typing never lands on it; macOS asks whether
AllInOneIME may notify you only before the first one, and if you say no, the line in General and the menu bar panel is all.
"Check for updates automatically", on the same page, turns the daily look itself off. Updating from the app works from 0.6.3
on; to update an older version, or if you prefer, install the new version's disk image over it, without uninstalling first.

To get new versions before everyone else, turn on "Get beta updates" on that page (0.8.0 and later; off by default, and this
Mac's own). A beta may have problems; one that holds up then goes to everyone as it is. Turn it off, and this Mac stays on
the version it has until a newer stable one is out: it never goes back to an older one.

Before upgrading, read the [changelog](../CHANGELOG.md): it has each version's changes and upgrade notes.

Updating to 0.6.3 from an earlier version: 0.6.3 is the first version signed with a Developer ID, so the keychain
doesn't yet know it as the app that saved your keys. The first time it needs each key it saved (an API key, the
AllInOneIME Cloud sign-in, an extension's password), macOS asks for your login password: enter it and click "Always
Allow". It doesn't ask again, also after later updates. Amazon Bedrock's keys are in `~/.aws/credentials`, which
isn't affected. Accessibility (System Settings → Privacy & Security → Accessibility), which pasting into terminals,
reading the selection and keeping a panel's keys from apps use, needs one step too: if AllInOneIME is listed, remove it and turn it on again when asked.

Updating from 0.7.1 or earlier: since 0.7.2, AllInOneIME has its own system identity (the bundle IDs macOS knows it by).
0.7.1 moves to it and carries your settings and saved API keys over, whether it updates itself (Settings → General → Update)
or the installer asks it to. An earlier version can't: update it to 0.7.1 first, or install anyway and enter your API keys
again. Either way, macOS lets only you add the new input method, and AllInOneIME can't type until you have: it opens
Settings → General with that step first (System Settings → Keyboard → Input Sources → + → English → AllInOneIME). The
earlier input source no longer works; its entry is taken out once you have. macOS also asks again for the permissions
you gave AllInOneIME, and AllInOneIME tells you which once.

To uninstall, open "Install AllInOneIME" and click Uninstall…. Settings and learned words are kept.

## Building from source

Building needs Xcode 26 or later (the macOS 26 SDK).

```sh
git clone https://github.com/MicroZ-LLC/AllInOneIME.git
cd AllInOneIME
make install
```

`make install` downloads librime and the app's Zhuyin, Wubi and shape code data and verifies them, builds, and installs into the same places; you add it to your input sources the same way.
The app it installs has no Chinese dictionaries (they're the Chinese language pack): an install that had them keeps them as the pack; otherwise add Chinese in Settings → Typing, which downloads the pack, as with the released app.
`make status` shows the installed version (`version:`) and whether it's in your input sources (`listed:`). To uninstall: `make uninstall`.

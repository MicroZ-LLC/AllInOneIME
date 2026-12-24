---
title: What is sent, and when
order: 22
description: You want to know what an input method with AI does with your text.
---

## When to use it

You want to know what an input method with AI does with your text.

## What happens

- **Ordinary typing** is not sent while autocomplete and Translate as You Type are off and no plugin or script looks up what you type. Text goes to your AI provider when you run an AI command.
- **The window in front** goes along only with commands that use it, such as “Ask AI · with what's in front”, `@reply` and `@agent`. The panel names it first. Autocomplete is the exception: while it is on, it sends a chat app's last messages by itself.
- **Autocomplete** is off by default. Once you turn it on on this Mac and sign in to AllInOneIME, each pause sends the text near the cursor to AllInOneIME Cloud: at most 1,500 characters before it and 200 after it. This is so whatever AI you chose, also Apple Intelligence or your own key. If you chose one of those so that your text stays there, leave autocomplete off. In chat apps it can read, such as Slack and WhatsApp, it also sends the last messages, other people's included. At most 600 characters of them go. To stop that, turn off **@ reads the window in front and the Chrome page** in **Settings → More Settings → Privacy**.
- **Translate as You Type** sends what you write to your AI provider to translate it, while you have it on.
- **Plugins with suggestions** may look up what you type after their prefix, without `@`: `#12` sends `12` to the website the plugin uses. Script extensions and your own Suggestions commands can get it too; they run on your Mac, but a script can send it on. Turn a plugin off in **Settings → Commands → Plugins**, or all suggestions in **Settings → More Settings → Suggestions**. **Apps without AI** does not stop them.
- **Password fields**: while macOS protects a field with secure input, nothing is sent to the AI. A few apps and web pages do not use it. AllInOneIME recognizes those with the Accessibility permission.

## Tips

- **Hide sensitive information before sending** replaces emails, numbers and keys with placeholders. Check that it is on, in **Settings → More Settings → Privacy**: installs from before 0.7.6 may have it off. It cannot recognize names or addresses: add those under **Words to hide**.
- It covers requests to your AI provider. Do not count on it for `@agent`, for plugins that use a website, or for script extensions: they can send your text as typed.
- **Apps without AI** turns AI off in the apps you choose.
- The update check once a day carries a random install ID, so we can count installs. You can turn that off.
- The full text is in the [privacy policy](https://allinoneime.com/privacy/).

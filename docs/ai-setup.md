[← Back to the README](../README.md)

# Setting up the AI: providers

Translations and rewrites go to the AI provider picked in Settings → AI. A new install starts on AllInOneIME Cloud: sign in, and there are 200 free requests a day. Autocomplete doesn't follow this choice: it always uses AllInOneIME Cloud, whatever you pick here. It is off by default, needs the AllInOneIME sign-in and has its own daily allowance, so it uses up none of these requests. On a Mac with Apple Intelligence, the AI can run on this Mac instead, with no account (see "Apple Intelligence on this Mac" below). Or use your own provider, the costs on your account: Amazon Bedrock in your AWS account, the Claude API, Gemini or an OpenAI-compatible service (see "Other AI providers" below).

## Amazon Bedrock

1. Enable Bedrock in the AWS console and make sure you can use the chosen model. The default is Claude Haiku 4.5; the first time you use an Anthropic model, you fill in a use-case form once.
   A model ID with a geography's prefix (`us.…`) is sent with your region's own (`eu.…` in Europe, `jp.…` in Tokyo; never `global.`), and Settings → AI shows which ID is sent.
2. Use an AWS profile allowed `bedrock:InvokeModelWithResponseStream`: static keys in `~/.aws/credentials`, or a profile
   that gets temporary credentials (`credential_process`, a role, SSO; see "AWS profiles" below).
3. Open "AllInOneIME Settings": you can find it in Spotlight or in Applications, or open it from the input method's icon in the menu bar → Settings….
   On the AI page, pick the profile, region and model, and click "Test Connection". The interface comes in English, 简体中文 (Simplified Chinese), 繁體中文 (Traditional Chinese), 日本語, 한국어, Deutsch, Français, Español and Português (Brasil). By default ("Follow the system" in Settings → More Settings → Interface and sync → "Interface language") it follows the system's preferred languages (System Settings → General → Language & Region): the first of them the app has, a region in its language (Deutsch for de-AT, Español for es-MX, Français for fr-CA), Traditional Chinese for zh-Hant, zh-TW and zh-HK, other Chinese Simplified, Brazilian Portuguese for Portugal's too (it reads better there than English), English when none is. Or pick one of them there, each listed in its own language.
   The settings window, the hints in the candidate panel and the input menu all follow it.
   Settings opens on Common; the search at the top of the sidebar finds any setting, or changes them as you describe
   (see [Settings](settings.md#settings-new)).

<img src="en/settings.png" width="420" alt="The settings window">

### AWS profiles

Any profile the AWS CLI can use without asking you anything works, from `~/.aws/config` and `~/.aws/credentials` (or the
files `AWS_CONFIG_FILE` and `AWS_SHARED_CREDENTIALS_FILE` name in your shell). Within a profile, the first of these that
it has is used, in the AWS CLI's order (a profile with both `role_arn` and keys is a role):

| Kind | In the profile | Refreshed |
| --- | --- | --- |
| Role | `role_arn` with `source_profile` (any kind here, chains too; a profile naming itself uses its own keys) or `credential_source = Environment`; `role_session_name`, `external_id`, `duration_seconds` | STS `AssumeRole` (in the profile's `region`, else us-east-1) again 5 minutes before they expire |
| SSO | `sso_account_id`, `sso_role_name` with `sso_session` and its `[sso-session …]` section (or the older `sso_start_url`, `sso_region`) | fetched again with your cached sign-in 5 minutes before they expire |
| Static keys | `aws_access_key_id`, `aws_secret_access_key` (and `aws_session_token`) in `~/.aws/credentials` | read again for each request |
| `credential_process` | `credential_process = /usr/local/bin/my-creds --profile dev` (split like a shell command, run without a shell, with your login shell's PATH, in your home folder, 60 s at most) | run again 5 minutes before its `Expiration`; with none, when AWS refuses the credentials |
| Static keys | the same keys in `~/.aws/config` | read again for each request |

With the profile "default" (or none chosen), the keys in your shell come first, as the AWS CLI takes them:
`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` and `AWS_SESSION_TOKEN`. A profile you name is never mixed with them.
`AWS_REGION` (or `AWS_DEFAULT_REGION`) in your shell wins over a profile's `region`, as in the AWS CLI; the Region field
in Settings wins over both.

- **Automatic:** credentials that expire are kept in memory (never written to disk) and fetched again 5 minutes before
  they do; with less than 10 minutes left, a request uses them and fetches new ones in the background, so typing doesn't
  wait for it. Requests at the same time wait for one fetch. When Bedrock answers that the credentials expired
  (`ExpiredTokenException` …), they're fetched again and the request is sent again, once.
- **SSO:** AllInOneIME uses the sign-in the AWS CLI keeps in `~/.aws/sso/cache` (only reads it) and can't sign in for you,
  since that needs a browser. When the sign-in ends, the candidate panel says "SSO sign-in expired: run aws sso login
  --profile X": run that in Terminal (Settings has Copy Command and Open in Terminal; Troubleshoot offers the command to
  copy), and AllInOneIME picks the new sign-in up by itself.
- **Not supported:** `mfa_serial` (an input method can't ask you for an MFA code: use `credential_process` or SSO, or let
  your CLI cache credentials), `credential_source = Ec2InstanceMetadata` or `EcsContainer` (not on a Mac), and web identity.
- **Known limits:** only PATH and the AWS file variables (`AWS_CONFIG_FILE`, `AWS_SHARED_CREDENTIALS_FILE`) come from
  your login shell, for `credential_process` too (not the rest of its environment). AllInOneIME doesn't renew
  `sso_session` tokens (the CLI's refresh token isn't used: the SSO cache is only read), so when the cached token lapses,
  run `aws sso login` (the AWS CLI also renews it whenever you use it).
- **Settings → AI** lists every profile with its kind ("dev — Role via base") and says of the chosen one when
  its credentials expire ("Role via base: credentials expire at 15:30", "SSO (signed in until 18:00)") or what to do.
  Test Connection fetches fresh credentials through the whole chain; Troubleshoot's checks report the same.
- Programs run and AWS is asked for credentials (`sts.<region>.amazonaws.com`, `portal.sso.<region>.amazonaws.com`) only
  when a request or Test Connection needs them: never to list profiles, never for Troubleshoot's checks.

## Other AI providers: Claude API, Gemini, OpenAI-compatible services

You don't need AWS: click Change ▾ in Settings → AI and pick one of the cards, paste an API key, click "Save", then "Test Connection". Your own key is for commands: Autocomplete, off by default, never uses it. It always uses AllInOneIME Cloud.

| Provider | Default model | API key |
|---|---|---|
| Claude API | `claude-haiku-5-5` (fastest, cheapest; Sonnet 5.5 and Opus 5.5 are more careful but slower and pricier) | [Claude Console](https://platform.claude.com) |
| Gemini API | `gemini-3.8-flash` | Google AI Studio |
| OpenAI-compatible | OpenAI's `gpt-6-luna` (or `gpt-5.4-mini`); "Common Services…" has DeepSeek, Qwen, Kimi, Zhipu GLM, SiliconFlow, OpenRouter and Ollama on this Mac: picking one fills in its base URL, then enter its model | The service's key; set the Base URL to its address, e.g. `https://api.deepseek.com/v1`, or `http://localhost:11434/v1` for Ollama on this Mac |

- API keys are kept in the login keychain, never in the config file; if you turn on "API keys and passwords" under Sync through iCloud, in iCloud Keychain instead, where `allinoneime-cli` and versions before 0.6.5 don't see them. Without one there, `ANTHROPIC_API_KEY`, `GEMINI_API_KEY` (or `GOOGLE_API_KEY`) and `OPENAI_API_KEY` from your shell are used, but only for their own service (api.anthropic.com, generativelanguage.googleapis.com, api.openai.com) and a server on this Mac (localhost): with another base URL (DeepSeek, a relay), save a key for it in Settings.
- The API key row says whether a key is set: "✓ Saved · ends in a1b2" (its last 4 characters, kept with it so the key itself isn't read to show them) with Replace… and Remove…, "✓ From $OPENAI_API_KEY" for one in your shell, or "No API key yet" with the field to paste it.
- "Thinking" is low by default for the Claude API and Gemini (not set for OpenAI-compatible services): the input method waits on every sentence, and less thinking is faster. For a model that doesn't take it, set `"effort": ""` under its provider in the config (none sent); Settings shows Thinking only when it isn't the default, with Restore Default.
- With Claude Opus 5.5 or Sonnet 5.5 chosen, requests carry the Claude API's refusal fallback (`fallbacks: "default"`): when a safety classifier declines, the server retries on another model.
- In the config file: `provider` (`"bedrock"`, `"anthropic"`, `"gemini"`, `"openai"`), and `model`, `baseURL`, `effort` and `temperature` under `anthropic`, `gemini` and `openai` (unset ones use the defaults).
- A model that refuses the temperature (a reasoning model, or one that won't take it along with top_p) is asked again without it, once, and from then on gets none; on Amazon Bedrock too. Which models is kept in `~/Library/Caches/AllInOneIME/unsupported-temperature.json` (their provider and name only); Settings → AI then says how many ("Models that get no temperature"), and Forget sends them the temperature again. Other models still get the one you set; Gemini and AllInOneIME Cloud are left as they are.
- An OpenAI-compatible service that answers a streamed request with nothing, or with an error after the stream started but before any answer text (not an HTTP error such as 401 or 429), gets the request again once without streaming. When the stream had nothing in it, or the error wasn't one of its `data:` events (a service that can't stream), and the request without streaming answers, that service and model are asked without streaming until the app restarts (kept in memory only, nowhere on disk), and Test Connection says "(without streaming…)"; after an error event (`data: {"error": …}`), likely a passing one, the next request streams again. An answer that had begun isn't sent again. Such an error is shown with its status and detail, under the name of the provider in use. A whole JSON answer (`Content-Type: application/json`) to a streamed request is read as the answer.

## Apple Intelligence on this Mac (macOS 26)

On a Mac with Apple Intelligence (Apple silicon, macOS 26 or later, turned on in System Settings → Apple Intelligence & Siri), choose "Apple on-device" in Settings → AI: no key, no cost, and what you send it with a command stays on the Mac. Autocomplete is different: it never uses this model. It is off by default; once you turn it on, each pause sends the text near the caret to AllInOneIME Cloud (see [Autocomplete](input.md#autocomplete-beta-new)). It uses the model built into macOS (the Foundation Models framework), with the same instructions and answer format as the other providers, but only the examples written in the sentence's own language (a small model copies an example's language too readily).

- It's a small model: its context is about 4K tokens (8K on macOS 27), so a long paragraph may be too long for it, and it speaks fewer languages (English, Chinese, Japanese, Korean, French, German, Spanish and a few more; not Hindi). Either one says so. Its results are below the cloud models', and its `@question` answers on facts and code are often wrong.
- Where it can't be used, it's listed greyed out with the reason (not supported on this Mac, turned off, model not ready), and the settings link to System Settings → Apple Intelligence & Siri. Before macOS 26 it isn't listed.
- The model is loaded as you write an AI command (its name typed or picked, or one highlighted in the command list) and as Translate as You Type turns on, at most once a minute, so ⏎ doesn't wait for it (about half a second after a short pause). Nothing is sent.
- The output tokens, temperature and timeout apply to it (`maxTokens`, `temperature`, `timeoutSeconds`; Settings shows them only when they aren't the default). In the config file: `"provider": "apple"`.

## Hiding sensitive information (new)

Settings → More Settings → Privacy → "Hide sensitive information before sending" (on by default for new installs since 0.7.6; an install from before
keeps its setting, off unless you turned it on): before a request goes
to the AI, what it finds in your text is replaced on the Mac with placeholders such as `[EMAIL_1]` (the same value, the
same placeholder), and the results get the real values back before they're shown or inserted. The panel says "2 items
hidden from the AI". Each kind is hidden while it's on; one set to `false` in the config isn't, and Settings then
shows it with Restore Default:

| Kind | For example | In the config |
| --- | --- | --- |
| Email addresses | `bob@example.com` | `emails` |
| Phone numbers | `+1 (555) 123-4567`, `138 0013 8000` | `phones` |
| Payment card numbers (Luhn-checked) | `4111 1111 1111 1111` | `cards` |
| API keys and tokens | known prefixes such as `sk-` or `ghp_`, long random strings | `keys` |
| IP addresses | `203.0.113.42`, `2001:db8::1` | `ips` |
| Your own words, in any case | a codename such as `Project Atlas`, a name | `customWords` |

- It applies to `@improve`, `@translate`, `@question`, your prompt commands and prompt plugins, and refining their results
  (the same placeholders), with every provider, including AllInOneIME Cloud and Apple Intelligence. Jargon list entries
  holding a value to hide aren't sent.
- It recognizes formatted values; it can't recognize names or addresses, so add those as your own words. `@agent`,
  plugins that fetch from a website (`@stock`) or open one (`@x`) and script extensions send text as typed. More
  under Privacy.
- In the config: `"redaction": {"enabled": true, "customWords": ["Project Atlas"]}`.

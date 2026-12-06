---
section: Added
---

## en

- Voice input is back (trial), with two ways to talk: hold `fn` on its own for about half a second, speak, and let go;
  or press `fn` and `⌃` together and let go to talk without holding a key, then do that again to stop (it also stops by itself after 30 seconds without a new word recognized, and after 10 minutes in all even if others keep talking or a TV is on: what was heard goes in, nothing is sent; nothing heard at all ends like `Esc`; holding `fn` never stops on its own; set the 10 minutes under the switch in Settings → Typing, "Hands-free talking stops after": 1, 5, 10, 30 or 60 minutes, or 1 to 60 as `voiceLimitMinutes` in the config file). What was heard
  goes into the field or the draft. Speech is recognized on this Mac and never uploaded. It is off until you turn it on
  in Settings → Typing ("Hold fn to talk, release to stop", `voiceInputOn` in the config file; a config from an earlier
  version doesn't turn it on); the first use asks for the microphone. `Esc` cancels; with a command typed, ⏎ (or your
  action key) stops and runs it once the words are recognized. `fn` with another key or a click never starts it: a key,
  a click or the pointer moved before it starts, and a key or a click while you hold it, and nothing is recorded or put
  in; `fn` `⌃` with a third key (`fn` `⌃` `←`, or the other `⌃`) is the system's or the app's. While you talk hands-free,
  a click or leaving the field drops the recording, and any other key stops it and puts in what was recognized so far
  before the key does what it does (`⌃V` then opens clipboard history). Locking the screen or the Mac going to sleep drops
  a recording, held or hands-free, as leaving the field does. Starting again while the last one is still being
  recognized puts in what was recognized of it first. Neither way starts while clipboard history is open; with the `@`
  list open, the command highlighted takes the words. A quick tap of `fn` says "Hold fn to talk" only where macOS does nothing on `fn`, so a tap that switches
  the input source or opens Emoji & Symbols says nothing. It needs a keyboard with an `fn` key that macOS sees. If macOS
  has its own action for `fn` (System Settings → Keyboard), the switch's note and Troubleshoot… say to set what pressing
  `fn` does to "Do Nothing" (Troubleshoot… opens the Keyboard settings); where `fn` changed the input source, `⌃Space`
  does that then. If another app also listens for `fn` held or `fn` `⌃` (WeChat's voice input does by default), both
  record: the switch's note says to turn that app's shortcuts off.

## zh-CN

- 语音输入回来了（试用），有两种说法：单独按住 `fn` 大约半秒再说话，松开结束；或者一起按下 `fn` 和 `⌃` 再松开，不用一直按着就能说，
  再这样按一次结束（30 秒没有识别出新的话也会自己结束，旁边一直有人说话或开着电视时满 10 分钟也会结束：听到的内容上屏，不会发送；什么都没听到就像按了 `Esc`；按住 `fn` 说话不会自己结束；这 10 分钟在设置 →「打字」开关下面的「不按键说话最长」里改：1、5、10、30 或 60 分钟，配置文件里的 `voiceLimitMinutes` 可以是 1 到 60）。听到的内容进入输入框或草稿。语音在这台 Mac 上识别，不上传。默认关闭，在设置 →「打字」里打开（「按住 fn 说话，
  松开结束」，配置文件里的 `voiceInputOn`；以前版本的配置不会打开它）；第一次使用时会请求麦克风权限。`Esc` 取消；写了命令时按 ⏎
  （或你设的执行键）会停止录音，识别完就执行。`fn` 加别的键或点鼠标不会触发它：开始前按了键、点了鼠标或移动了指针，或按住时按了键、
  点了鼠标，就什么都不录、不上屏；`fn` `⌃` 再加第三个键（`fn` `⌃` `←`，或者另一个 `⌃`）归系统或 App。不按键说话时，点鼠标或离开输入框会丢掉这段录音，
  按别的键会先停止录音、把已经识别出的话上屏，再执行那个键（这时 `⌃V` 会打开剪贴板历史）。锁屏或 Mac 睡眠时，不管是按住还是不按键的录音，
  都会像离开输入框一样丢掉。上一段还在识别时再开始录音，会先把上一段已经识别出的话上屏。剪贴板历史打开时两种方式都不会开始录音；
  `@` 列表打开时，说的话交给高亮的那条命令。快速按一下 `fn` 只在 macOS 对 `fn` 不执行任何操作时才提示「按住 fn 说话」，
  按 `fn` 切换输入法或打开表情与符号时不会提示。键盘要有 macOS 收得到的 `fn` 键；如果 macOS 自己也给 `fn` 安排了操作（系统设置 →
  「键盘」），开关下面的说明和「排查问题…」会提醒你把按下 `fn` 键时的操作改成「不执行任何操作」（「排查问题…」可以直接打开键盘设置）；
  原来用 `fn` 切换输入法的，之后改用 `⌃空格`。如果别的 App 也在听长按 `fn` 或 `fn` `⌃`（微信的语音输入默认就是），两边会同时录音：
  开关下面的说明会提醒你在那个 App 里关掉这些快捷键。

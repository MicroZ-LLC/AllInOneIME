# Third-party components

`make deps` downloads these (pinned versions, checked against SHA-256) and `make app` bundles them
into `AllInOneIME.app`; the release disk image (`make dmg`) carries the same files. Those the table places in the
Chinese language pack are not in the app or on the disk image: `make pack` puts them in the pack, downloaded when
Chinese is added. Nothing GPL (not the LGPL) is in the app (since 0.7.7): no file whose own header says GPL, and nothing
from a repository licensed under the GPL (rime-ice's Lua scripts and lunar database are the Chinese pack's, in its
`lua/`); `make app` checks every file it built (`Scripts/check-bundle-licenses.sh`, with the list at the end of this
file). The one text of the GPL in the app is the license document the LGPL-3.0 asks to go with the LGPL data (below).
They are not stored in this repository.

| Component | Version | License | Source |
|---|---|---|---|
| librime (Rime input method engine), official macOS release build | 1.16.1 (de4700e) | BSD-3-Clause | https://github.com/rime/librime |
| librime-lua (plugin, in the release build) | 68f9c36 | BSD-3-Clause | https://github.com/hchunhui/librime-lua |
| librime-octagram (plugin, in the release build) | dfcc151 | BSD-3-Clause | https://github.com/lotem/librime-octagram |
| librime-predict (plugin, in the release build) | 920bd41 | BSD-3-Clause | https://github.com/rime/librime-predict |
| rime-ice 雾凇拼音 (schemas, dictionaries, Lua scripts and lunar database, all in the Chinese language pack: nothing of it in the app) | 2026.06.30 | GPL-3.0 | https://github.com/iDvel/rime-ice |
| OpenCC conversion data for Traditional characters (`s2twp.json`, `s2hk.json`, `s2tw.json`, and for Zhuyin and Quick `t2tw.json`, `t2hk.json`, `t2s.json`, with their `.ocd2` dictionaries, in the app's `Contents/SharedSupport/opencc`), from librime's own build of its dependencies (`rime-deps-de4700e-macOS-universal.tar.bz2`) | 556ed22, as pinned by librime 1.16.1 | Apache-2.0 | https://github.com/BYVoid/OpenCC |
| rime-bopomofo 注音 (Zhuyin's `bopomofo` schema and `zhuyin.yaml`, in the app's `Contents/SharedSupport/rime-zhuyin`) | 6085c9a | LGPL-3.0 | https://github.com/rime/rime-bopomofo |
| rime-terra-pinyin 地球拼音 (`terra_pinyin.dict.yaml`, the dictionary Zhuyin types from, in `rime-zhuyin`) | 723e51b | LGPL-3.0 | https://github.com/rime/rime-terra-pinyin |
| rime-stroke 五筆畫 (`stroke.schema.yaml`, `stroke.dict.yaml`: Zhuyin's reverse lookup by strokes, in `rime-zhuyin`) | 1e8fff9 | LGPL-3.0 | https://github.com/rime/rime-stroke |
| rime-essay 八股文 (`essay.txt`, the word list that weighs the words of both dictionaries, and of Quick's, in `rime-zhuyin`) | 054920d | LGPL-3.0 | https://github.com/rime/rime-essay |
| rime-wubi 五笔 86 (Wubi's `wubi86` schema and its dictionary `wubi86.dict.yaml`, in the app's `Contents/SharedSupport/rime-wubi`) | 152a0d3 | LGPL-3.0 | https://github.com/rime/rime-wubi |
| rime-quick 速成 (Quick's `quick5` schema, its dictionary `quick5.dict.yaml` and the characters it adds, `quick5.supplement.dict.yaml`, in the Chinese language pack, not the app: see below) | 207d1ef | LGPL-3.0 | https://github.com/rime/rime-quick |
| rime-cangjie 倉頡 (`cangjie5.base.dict.yaml`, the Cangjie table Quick's dictionary imports, in the Chinese language pack, not the app; its header says "License: GPL": see below) | fcb3d7d | LGPL-3.0 (the repository's LICENSE) | https://github.com/rime/rime-cangjie |
| rime-lua-aux-code 辅助码 (its filter `lua/aux_code.lua`, unmodified, with the app's other Lua in `Contents/SharedSupport/rime-lua`; never its updater; and its tables of shape codes in `Contents/SharedSupport/rime-aux-code/aux_code`: `flypy_full.txt` 鹤形, its own, and those below but Cangjie's, which is in the Chinese language pack) | f978003 | MIT | https://github.com/HowcanoeWang/rime-lua-aux-code |
| moqima-tables 墨奇码 (`moqi_aux_code.txt`, as rime-lua-aux-code has it, in `rime-aux-code/aux_code`) | rime-lua-aux-code's f978003; license at 6d8ba8f | MIT | https://github.com/gaboolic/moqima-tables |
| rime-wubi 五笔 86 (`wubi86-code.txt`, rime-lua-aux-code's table of the Wubi 86 codes from rime-wubi's dictionary, in `rime-aux-code/aux_code`) | rime-lua-aux-code's f978003; license at 152a0d3 | LGPL-3.0 | https://github.com/rime/rime-wubi |
| rime-cangjie 仓颉 (`cangjie5_quick_code.txt`, rime-lua-aux-code's table of Cangjie 5's first and last codes from rime-cangjie's dictionary, in the Chinese language pack's `aux_code`, not the app) | rime-lua-aux-code's f978003; license at fcb3d7d | LGPL-3.0 | https://github.com/rime/rime-cangjie |

Every Lua file, and the lunar database, with its license and where it is. The app's own two are linked into the
Chinese pack's `lua/` beside rime-ice's (`LanguagePackStore.linkCode`), never in place of one; with a pack from before
1.1.0 (no `lua/` of its own) they are linked into a folder made for them, and each of rime-ice's scripts the pack's
schemas name gets a stand-in of the app's own there, which does nothing (`LuaStandIn`), until the newer pack is there:

| File | What it does | License | From | Where |
|---|---|---|---|---|
| `lua/autocap_filter.lua` | English words capitalized as typed (Hello, HELLO) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/calc_translator.lua` | the calculator: `cC` then an expression | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/cn_en_spacer.lua` | a space around English in mixed words (not in rime-ice's schemas) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/convert_ar_num_to_zh.lua` | digits as Chinese numerals, for the dates' scripts | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/corrector.lua` | the right reading or writing of a word often mistyped, in the candidate's comment | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/date_translator.lua` | the date, time, week and timestamps: `rq`, `sj`, `xq`, `dt`, `ts` | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/debuger.lua` | a debugging filter (not in rime-ice's schemas) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/en_spacer.lua` | a space between English words (not in rime-ice's schemas) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/force_gc.lua` | Lua's memory collected after each key | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/is_in_user_dict.lua` | a mark on words learned (not in rime-ice's schemas) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/long_word_filter.lua` | longer words first | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/lunar.lua` | the lunar date: `nl`, and `N` then a date (20250129) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/number_translator.lua` | numbers in Chinese capitals: `R` then a number | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/pin_cand_filter.lua` | candidates pinned first | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/reduce_english_filter.lua` | some English words lower among the candidates | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/search.lua` | the radicals' pinyin after "`" (the shape codes' own filter takes its place when one is picked) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/select_character.lua` | a word's first or last character picked with `[` and `]` | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/t9_preedit.lua` | the nine-key layout's line (rime-ice's t9 schema, not deployed) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/unicode.lua` | a character by its code: `U` then hex | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/uuid.lua` | a new UUID: `uuid` | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/v_filter.lua` | single characters first after `v` | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/cold_word_drop/drop_words.lua` | words hidden or lowered (rime-ice's cold_word_drop, not in its schemas) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/cold_word_drop/filter.lua` | words hidden or lowered (rime-ice's cold_word_drop, not in its schemas) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/cold_word_drop/hide_words.lua` | words hidden or lowered (rime-ice's cold_word_drop, not in its schemas) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/cold_word_drop/logger.lua` | words hidden or lowered (rime-ice's cold_word_drop, not in its schemas) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/cold_word_drop/metatable.lua` | words hidden or lowered (rime-ice's cold_word_drop, not in its schemas) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/cold_word_drop/processor.lua` | words hidden or lowered (rime-ice's cold_word_drop, not in its schemas) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/cold_word_drop/reduce_freq_words.lua` | words hidden or lowered (rime-ice's cold_word_drop, not in its schemas) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/cold_word_drop/string.lua` | words hidden or lowered (rime-ice's cold_word_drop, not in its schemas) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/lunar.db` | the lunar calendar's data, which `lunar.lua` reads (copied into the Rime user folder) | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `lua/LICENSE` | rime-ice's license (the GPL-3.0's text), beside its scripts | GPL-3.0 | rime-ice 2026.06.30 | Chinese language pack (since 1.1.0) |
| `aux_code.lua` | the shape codes' filter (`ShapeCode`) | MIT | rime-lua-aux-code f978003 | the app, `Contents/SharedSupport/rime-lua`, linked into the pack's `lua/` |
| `allinoneime_removed.lua` | the filter of the candidates removed (`RemovedCandidates`) | FSL-1.1-ALv2 (AllInOneIME's own) | this repository, `Resources/rime/lua` | the app, `Contents/SharedSupport/rime-lua`, linked into the pack's `lua/` |
| `lua/<module>.lua`, a stand-in (first line `-- AllInOneIME stand-in`) for each of rime-ice's modules a pack from before 1.1.0 has no script for (`date_translator.lua`, `search.lua`, …) | nothing: a translator gives no candidate, a filter passes them on, a processor lets the key go on; no line of rime-ice's in it | FSL-1.1-ALv2 (AllInOneIME's own) | the core's repository (MicroZ-LLC/AllInOneIME-Core), written by the app from its `Sources/AllInOneIMECore/LuaStandIn.swift` (not a file the app carries) | the pack's `lua/` (1.0.0), written at each engine start; gone once the pack has the module's own script |

In the app's resources (the core's
[`Sources/AllInOneIMECore/Resources/RedactionWords.txt`](https://github.com/MicroZ-LLC/AllInOneIME-Core/blob/mainline/Sources/AllInOneIMECore/Resources/RedactionWords.txt),
in its repository, MicroZ-LLC/AllInOneIME-Core, generated by its
[`Scripts/make-redaction-words.swift`](https://github.com/MicroZ-LLC/AllInOneIME-Core/blob/mainline/Scripts/make-redaction-words.swift) from the copy in macOS,
`/usr/share/dict/web2`):

| Component | Version | License | Source |
|---|---|---|---|
| web2, Webster's Second International word list (the English words that tell a key from text when hiding sensitive information) | 1934 edition, as in macOS (SHA-256 be41ad97…) | Public domain | macOS's /usr/share/dict, from BSD (its README: the 1934 copyright has lapsed) |

Also in the app's resources (the core's `Sources/AllInOneIMECore/Resources/NamedGlyphs.txt`, generated by its
`Scripts/make-named-glyphs.py`):

| Component | Version | License | Source |
|---|---|---|---|
| Unicode CLDR annotations (the names of emoji and symbols in English, Chinese and Traditional Chinese), with Unicode's `emoji-test.txt` for the emoji versions | CLDR release-49; emoji-test 18.0, emoji up to 15.0 kept | Unicode-3.0 (below) | https://github.com/unicode-org/cldr, https://unicode.org/Public/emoji/ |

Drawn in Settings → AI (`Resources/AILogos/*.svg`, made into the PDFs the app carries by
`Scripts/make-ai-logos.swift`), one color: the marks are their owners' trademarks, shown only to name their products:

| Component | Version | License | Source |
|---|---|---|---|
| Simple Icons: Claude, Anthropic, OpenAI, Google Gemini, Amazon Web Services and Apple logos | as published in November 2026 | CC0-1.0 | https://simpleicons.org |
| Kiro's mark, made one color with its eyes cut out | from kiro.dev, November 2026 | Kiro's (Amazon's) trademark | https://kiro.dev |
| Google Antigravity's mark, its outline alone in one color | from antigravity.google, November 2026 | Google's trademark | https://antigravity.google |

The librime release build has these compiled into `librime.1.dylib` and its plugins (Lua into
librime-lua); versions as pinned by librime 1.16.1:

| Component | Version | License | Source |
|---|---|---|---|
| Boost (header-only parts) | 1.89.0 | BSL-1.0 | https://www.boost.org |
| glog | 7b134a5 | BSD-3-Clause | https://github.com/google/glog |
| LevelDB | 99b3c03 | BSD-3-Clause | https://github.com/google/leveldb |
| yaml-cpp | 2f86d13 | MIT | https://github.com/jbeder/yaml-cpp |
| OpenCC | 556ed22 | Apache-2.0 | https://github.com/BYVoid/OpenCC |
| marisa-trie (in OpenCC) | 0.2.6 | BSD-2-Clause (or LGPL-2.1-or-later; used under BSD-2-Clause) | https://github.com/s-yata/marisa-trie |
| darts-clone (in OpenCC) | 0.32 | BSD-2-Clause | https://github.com/s-yata/darts-clone |
| RapidJSON (in OpenCC) | 1.1.0 | MIT | https://github.com/Tencent/rapidjson |
| Lua (in librime-lua) | 5.4.8 | MIT | https://www.lua.org |

## BSD-3-Clause notices

librime and librime-octagram: Copyright (c) 2014, RIME Developers.
librime-predict: Copyright (c) 2023, RIME Developers.
librime-lua: Copyright (c) 2021, librime-lua Developers.
All rights reserved.

Redistribution and use in source and binary forms, with or without modification, are permitted
provided that the following conditions are met:

* Redistributions of source code must retain the above copyright notice, this list of conditions
  and the following disclaimer.
* Redistributions in binary form must reproduce the above copyright notice, this list of conditions
  and the following disclaimer in the documentation and/or other materials provided with the
  distribution.
* Neither the name of the copyright holder nor the names of its contributors may be used to endorse
  or promote products derived from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR
IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND
FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR
CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE
USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

### glog

```
Copyright (c) 2024, Google Inc.
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are
met:

    * Redistributions of source code must retain the above copyright
notice, this list of conditions and the following disclaimer.
    * Redistributions in binary form must reproduce the above
copyright notice, this list of conditions and the following disclaimer
in the documentation and/or other materials provided with the
distribution.
    * Neither the name of Google Inc. nor the names of its
contributors may be used to endorse or promote products derived from
this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
"AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

### LevelDB

```
Copyright (c) 2011 The LevelDB Authors. All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are
met:

   * Redistributions of source code must retain the above copyright
notice, this list of conditions and the following disclaimer.
   * Redistributions in binary form must reproduce the above
copyright notice, this list of conditions and the following disclaimer
in the documentation and/or other materials provided with the
distribution.
   * Neither the name of Google Inc. nor the names of its
contributors may be used to endorse or promote products derived from
this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
"AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

## BSD-2-Clause notices

### marisa-trie

```
Copyright (c) 2010-2019, Susumu Yata
All rights reserved.

Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:

- Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.
- Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

### darts-clone

```
Copyright (c) 2008-2014, Susumu Yata
All rights reserved.

Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:

* Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.
* Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```

## MIT notices

### yaml-cpp

```
Copyright (c) 2008-2015 Jesse Beder.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
```

### RapidJSON

```
Tencent is pleased to support the open source community by making RapidJSON available.

Copyright (C) 2015 THL A29 Limited, a Tencent company, and Milo Yip.  All rights reserved.

Terms of the MIT License:
--------------------------------------------------------------------

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```

### Lua

```
Copyright © 1994–2025 Lua.org, PUC-Rio.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
```

### rime-lua-aux-code

```
Copyright (c) 2023 浩瀚猫

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### moqima-tables

```
Copyright (c) 2024 gaboolic

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Boost Software License 1.0

```
Boost Software License - Version 1.0 - August 17th, 2003

Permission is hereby granted, free of charge, to any person or organization
obtaining a copy of the software and accompanying documentation covered by
this license (the "Software") to use, reproduce, display, distribute,
execute, and transmit the Software, and to prepare derivative works of the
Software, and to permit third-parties to whom the Software is furnished to
do so, all subject to the following:

The copyright notices in the Software and this entire statement, including
the above license grant, this restriction and the following disclaimer,
must be included in all copies of the Software, in whole or in part, and
all derivative works of the Software, unless such copies or derivative
works are solely in the form of machine-executable object code generated by
a source language processor.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE, TITLE AND NON-INFRINGEMENT. IN NO EVENT
SHALL THE COPYRIGHT HOLDERS OR ANYONE DISTRIBUTING THE SOFTWARE BE LIABLE
FOR ANY DAMAGES OR OTHER LIABILITY, WHETHER IN CONTRACT, TORT OR OTHERWISE,
ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
DEALINGS IN THE SOFTWARE.
```

## Apache License 2.0 (OpenCC)

OpenCC (Open Chinese Convert): Copyright 2010-2020 Carbo Kuo <byvoid@byvoid.com>, as stated in its
source files (https://github.com/BYVoid/OpenCC). Licensed under the Apache License, Version 2.0;
OpenCC has no NOTICE file. This covers both its code, compiled into librime, and its conversion data
(the configs and dictionaries in `Contents/SharedSupport/opencc`), which the app carries unmodified.
The license:

```
Apache License
                           Version 2.0, January 2004
                        http://www.apache.org/licenses/

   TERMS AND CONDITIONS FOR USE, REPRODUCTION, AND DISTRIBUTION

   1. Definitions.

      "License" shall mean the terms and conditions for use, reproduction,
      and distribution as defined by Sections 1 through 9 of this document.

      "Licensor" shall mean the copyright owner or entity authorized by
      the copyright owner that is granting the License.

      "Legal Entity" shall mean the union of the acting entity and all
      other entities that control, are controlled by, or are under common
      control with that entity. For the purposes of this definition,
      "control" means (i) the power, direct or indirect, to cause the
      direction or management of such entity, whether by contract or
      otherwise, or (ii) ownership of fifty percent (50%) or more of the
      outstanding shares, or (iii) beneficial ownership of such entity.

      "You" (or "Your") shall mean an individual or Legal Entity
      exercising permissions granted by this License.

      "Source" form shall mean the preferred form for making modifications,
      including but not limited to software source code, documentation
      source, and configuration files.

      "Object" form shall mean any form resulting from mechanical
      transformation or translation of a Source form, including but
      not limited to compiled object code, generated documentation,
      and conversions to other media types.

      "Work" shall mean the work of authorship, whether in Source or
      Object form, made available under the License, as indicated by a
      copyright notice that is included in or attached to the work
      (an example is provided in the Appendix below).

      "Derivative Works" shall mean any work, whether in Source or Object
      form, that is based on (or derived from) the Work and for which the
      editorial revisions, annotations, elaborations, or other modifications
      represent, as a whole, an original work of authorship. For the purposes
      of this License, Derivative Works shall not include works that remain
      separable from, or merely link (or bind by name) to the interfaces of,
      the Work and Derivative Works thereof.

      "Contribution" shall mean any work of authorship, including
      the original version of the Work and any modifications or additions
      to that Work or Derivative Works thereof, that is intentionally
      submitted to Licensor for inclusion in the Work by the copyright owner
      or by an individual or Legal Entity authorized to submit on behalf of
      the copyright owner. For the purposes of this definition, "submitted"
      means any form of electronic, verbal, or written communication sent
      to the Licensor or its representatives, including but not limited to
      communication on electronic mailing lists, source code control systems,
      and issue tracking systems that are managed by, or on behalf of, the
      Licensor for the purpose of discussing and improving the Work, but
      excluding communication that is conspicuously marked or otherwise
      designated in writing by the copyright owner as "Not a Contribution."

      "Contributor" shall mean Licensor and any individual or Legal Entity
      on behalf of whom a Contribution has been received by Licensor and
      subsequently incorporated within the Work.

   2. Grant of Copyright License. Subject to the terms and conditions of
      this License, each Contributor hereby grants to You a perpetual,
      worldwide, non-exclusive, no-charge, royalty-free, irrevocable
      copyright license to reproduce, prepare Derivative Works of,
      publicly display, publicly perform, sublicense, and distribute the
      Work and such Derivative Works in Source or Object form.

   3. Grant of Patent License. Subject to the terms and conditions of
      this License, each Contributor hereby grants to You a perpetual,
      worldwide, non-exclusive, no-charge, royalty-free, irrevocable
      (except as stated in this section) patent license to make, have made,
      use, offer to sell, sell, import, and otherwise transfer the Work,
      where such license applies only to those patent claims licensable
      by such Contributor that are necessarily infringed by their
      Contribution(s) alone or by combination of their Contribution(s)
      with the Work to which such Contribution(s) was submitted. If You
      institute patent litigation against any entity (including a
      cross-claim or counterclaim in a lawsuit) alleging that the Work
      or a Contribution incorporated within the Work constitutes direct
      or contributory patent infringement, then any patent licenses
      granted to You under this License for that Work shall terminate
      as of the date such litigation is filed.

   4. Redistribution. You may reproduce and distribute copies of the
      Work or Derivative Works thereof in any medium, with or without
      modifications, and in Source or Object form, provided that You
      meet the following conditions:

      (a) You must give any other recipients of the Work or
          Derivative Works a copy of this License; and

      (b) You must cause any modified files to carry prominent notices
          stating that You changed the files; and

      (c) You must retain, in the Source form of any Derivative Works
          that You distribute, all copyright, patent, trademark, and
          attribution notices from the Source form of the Work,
          excluding those notices that do not pertain to any part of
          the Derivative Works; and

      (d) If the Work includes a "NOTICE" text file as part of its
          distribution, then any Derivative Works that You distribute must
          include a readable copy of the attribution notices contained
          within such NOTICE file, excluding those notices that do not
          pertain to any part of the Derivative Works, in at least one
          of the following places: within a NOTICE text file distributed
          as part of the Derivative Works; within the Source form or
          documentation, if provided along with the Derivative Works; or,
          within a display generated by the Derivative Works, if and
          wherever such third-party notices normally appear. The contents
          of the NOTICE file are for informational purposes only and
          do not modify the License. You may add Your own attribution
          notices within Derivative Works that You distribute, alongside
          or as an addendum to the NOTICE text from the Work, provided
          that such additional attribution notices cannot be construed
          as modifying the License.

      You may add Your own copyright statement to Your modifications and
      may provide additional or different license terms and conditions
      for use, reproduction, or distribution of Your modifications, or
      for any such Derivative Works as a whole, provided Your use,
      reproduction, and distribution of the Work otherwise complies with
      the conditions stated in this License.

   5. Submission of Contributions. Unless You explicitly state otherwise,
      any Contribution intentionally submitted for inclusion in the Work
      by You to the Licensor shall be under the terms and conditions of
      this License, without any additional terms or conditions.
      Notwithstanding the above, nothing herein shall supersede or modify
      the terms of any separate license agreement you may have executed
      with Licensor regarding such Contributions.

   6. Trademarks. This License does not grant permission to use the trade
      names, trademarks, service marks, or product names of the Licensor,
      except as required for reasonable and customary use in describing the
      origin of the Work and reproducing the content of the NOTICE file.

   7. Disclaimer of Warranty. Unless required by applicable law or
      agreed to in writing, Licensor provides the Work (and each
      Contributor provides its Contributions) on an "AS IS" BASIS,
      WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or
      implied, including, without limitation, any warranties or conditions
      of TITLE, NON-INFRINGEMENT, MERCHANTABILITY, or FITNESS FOR A
      PARTICULAR PURPOSE. You are solely responsible for determining the
      appropriateness of using or redistributing the Work and assume any
      risks associated with Your exercise of permissions under this License.

   8. Limitation of Liability. In no event and under no legal theory,
      whether in tort (including negligence), contract, or otherwise,
      unless required by applicable law (such as deliberate and grossly
      negligent acts) or agreed to in writing, shall any Contributor be
      liable to You for damages, including any direct, indirect, special,
      incidental, or consequential damages of any character arising as a
      result of this License or out of the use or inability to use the
      Work (including but not limited to damages for loss of goodwill,
      work stoppage, computer failure or malfunction, or any and all
      other commercial damages or losses), even if such Contributor
      has been advised of the possibility of such damages.

   9. Accepting Warranty or Additional Liability. While redistributing
      the Work or Derivative Works thereof, You may choose to offer,
      and charge a fee for, acceptance of support, warranty, indemnity,
      or other liability obligations and/or rights consistent with this
      License. However, in accepting such obligations, You may act only
      on Your own behalf and on Your sole responsibility, not on behalf
      of any other Contributor, and only if You agree to indemnify,
      defend, and hold each Contributor harmless for any liability
      incurred by, or claims asserted against, such Contributor by reason
      of your accepting any such warranty or additional liability.

   END OF TERMS AND CONDITIONS

   APPENDIX: How to apply the Apache License to your work.

      To apply the Apache License to your work, attach the following
      boilerplate notice, with the fields enclosed by brackets "[]"
      replaced with your own identifying information. (Don't include
      the brackets!)  The text should be enclosed in the appropriate
      comment syntax for the file format. We also recommend that a
      file or class name and description of purpose be included on the
      same "printed page" as the copyright notice for easier
      identification within third-party archives.

   Copyright [yyyy] [name of copyright owner]

   Licensed under the Apache License, Version 2.0 (the "License");
   you may not use this file except in compliance with the License.
   You may obtain a copy of the License at

       http://www.apache.org/licenses/LICENSE-2.0

   Unless required by applicable law or agreed to in writing, software
   distributed under the License is distributed on an "AS IS" BASIS,
   WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
   See the License for the specific language governing permissions and
   limitations under the License.
```

## rime-ice

rime-ice is licensed under the GNU General Public License v3.0 (not the license of AllInOneIME itself). Nothing of it is
in the app bundle or on the disk image (since 0.7.7): its source (schemas, dictionaries, its LICENSE), unmodified, with
dictionaries prebuilt from it, is the Chinese language pack (zh-pinyin), downloaded when Chinese is added; since the
pack's 1.1.0 its Lua scripts and lunar database too, unmodified, in the pack's `lua/` with rime-ice's LICENSE beside
them (before, the app carried them). Its full text is `LICENSE` and `lua/LICENSE` in the pack. AllInOneIME's own Lua
(above) is linked into the pack's `lua/` beside them; what AllInOneIME changes of rime-ice's schemas, it changes in a
patch of its own in the Rime user folder (`rime_ice.custom.yaml`).

## rime-bopomofo, rime-terra-pinyin, rime-stroke and rime-essay (Zhuyin)

These are licensed under the GNU Lesser General Public License v3.0 (not the license of AllInOneIME itself), which
incorporates the GNU General Public License v3.0 (its text, which the LGPL-3.0 asks to go with it, is `Contents/Resources/licenses/GPL-3.0.txt` in the app and `LICENSE-GPL-3.0.txt` on the disk image: see the end of this file). Their copyright holders, as
each repository's AUTHORS file lists them: rime-bopomofo, Gong Chen (佛振); rime-terra-pinyin, Gong Chen and Kunki
Chiu, with data refined from Chewing (新酷音, LGPL), OpenCC (Apache-2.0), Android Pinyin IME (Apache-2.0) and
moedict.tw (萌典, CC0 1.0); rime-stroke, 四季的風, 雪齋, Kunki Chou and 宋天, redistributed under the LGPL after the
licensing statement of the CNS11643 database; rime-essay, Gong Chen, Kunki Chiu and ksqsf, with data refined from the
same sources. The files Zhuyin uses are included unmodified in the app bundle under `Contents/SharedSupport/rime-zhuyin`
(what AllInOneIME changes, it changes in a patch of its own in the Rime user folder, `bopomofo.custom.yaml`), each
repository's LICENSE and AUTHORS beside them in `rime-zhuyin/<repository>/`; the license's text is also
`LICENSE-Zhuyin-data-LGPL-3.0.txt` on the disk image. Their source is at the commits listed above.

## rime-wubi (Wubi 86)

Its schema and dictionary are licensed under the GNU Lesser General Public License v3.0 (not the license of AllInOneIME
itself), which incorporates the GNU General Public License v3.0 (its text, which the LGPL-3.0 asks to go with it, is `Contents/Resources/licenses/GPL-3.0.txt` in the app and `LICENSE-GPL-3.0.txt` on the disk image: see the end of this file). Their copyright
holders, as its AUTHORS file lists them: the dictionary, `wubi86.dict.yaml`, derived from ibus-table by acevery (Yu
Yuwei), based on the original work of 王永民 (Wang Yongmin, public domain); the schema, `wubi86.schema.yaml`, Gong Chen.
The files Wubi uses are included unmodified in the app bundle under `Contents/SharedSupport/rime-wubi` (what AllInOneIME
changes, it changes in a patch of its own in the Rime user folder, `wubi86.custom.yaml`), with rime-wubi's LICENSE and
AUTHORS beside them; the license's text is also `LICENSE-Wubi-data-LGPL-3.0.txt` on the disk image. Their source is at
the commit listed above.

## rime-quick and rime-cangjie (Quick)

The files Quick uses are licensed under the GNU Lesser General Public License v3.0 (not the license of AllInOneIME
itself), each repository's LICENSE, which incorporates the GNU General Public License v3.0 (the pack has its text,
rime-ice's LICENSE). Their copyright holders, as each repository's AUTHORS file lists them: the dictionaries,
`quick5.dict.yaml` and rime-cangjie's, derived from ibus-table by acevery (Yu Yuwei), based on the original work of
朱邦復 (Chu Bong-Foo, public domain); the schema, `quick5.schema.yaml`, Gong Chen. `quick5.supplement.dict.yaml` has no
header of its own: rime-quick's LICENSE covers it. The header of `cangjie5.base.dict.yaml`, the Cangjie table
`quick5.dict.yaml` imports, says "License: GPL" (a line from rime-cangjie's `cangjie5.dict.yaml` of 2012; its
characters' codes are from 《五倉世紀》 by 倉頡之友, www.chinesecj.com, its phrase stems by 惜緣, revised by 佛振 in
2012), while rime-cangjie's LICENSE and AUTHORS say LGPL-3.0; it is included unmodified, with its source at the commit
listed above, under either reading. Because of that header, these files are not in the app bundle or on the disk image
(since 0.7.7): they are in the Chinese language pack (zh-pinyin, since its version 1.1.0), downloaded when Chinese is
added, as rime-ice's schemas and dictionaries are, unmodified at the pack's top (what AllInOneIME changes, it changes in
a patch of its own in the Rime user folder, `quick5.custom.yaml`), each repository's LICENSE and AUTHORS beside them in
the pack's `rime-quick/` and `rime-cangjie/`. Their source is at the commits listed above.

## rime-wubi and rime-cangjie (shape codes)

The tables of shape codes from them, `wubi86-code.txt` and `cangjie5_quick_code.txt` (made by rime-lua-aux-code's
contributors from rime-wubi's and rime-cangjie's dictionaries), are licensed under the GNU Lesser General Public License
v3.0 (not the license of AllInOneIME itself), as those repositories are. Their copyright holders, as each repository's
AUTHORS file lists them: rime-wubi's dictionary, derived from ibus-table by acevery (Yu Yuwei), based on the original
work of 王永民 (Wang Yongmin, public domain); rime-cangjie's, derived from ibus-table by acevery (Yu Yuwei), based on the
original work of 朱邦復 (Chu Bong-Foo, public domain); their schemas, Gong Chen. `wubi86-code.txt` is included unmodified
in the app bundle under `Contents/SharedSupport/rime-aux-code/aux_code` (what AllInOneIME changes, it changes in the
patch of its own in the Rime user folder), rime-wubi's LICENSE and AUTHORS beside it in `rime-aux-code/rime-wubi/`; the
license's text is also `LICENSE-Zhuyin-data-LGPL-3.0.txt` on the disk image. `cangjie5_quick_code.txt` is made from
rime-cangjie's `cangjie5.dict.yaml`, whose header says "License: GPL" as its `cangjie5.base.dict.yaml`'s does (above):
it is not in the app bundle or on the disk image (since 0.7.7) but in the Chinese language pack (since its 1.1.0),
unmodified in its `aux_code`, with rime-cangjie's LICENSE and AUTHORS in the pack's `rime-cangjie/`. Their source is
rime-lua-aux-code at the commit listed above. rime-lua-aux-code's 自然码 table (from copperay/ZRM_Aux-code, which has no license and says
"禁止商用", no commercial use) is not included.

## The GNU General Public License v3.0's text (required by LGPL-3.0)

The LGPL-3.0, under which Zhuyin's and Wubi's data and the Wubi 86 shape codes' table are in the app, incorporates the
GNU General Public License v3.0 and asks that a copy of both go with the work. The GPL-3.0's text is therefore in the
app as `Contents/Resources/licenses/GPL-3.0.txt` (required by LGPL-3.0; the FSF's text, unmodified:
https://www.gnu.org/licenses/gpl-3.0.txt) and on the disk image as `LICENSE-GPL-3.0.txt`. It is a license document
only: nothing in the app is licensed under the GPL.

## Unicode License V3 (CLDR's annotations)

```
UNICODE LICENSE V3

COPYRIGHT AND PERMISSION NOTICE

Copyright © 1991-2026 Unicode, Inc.

NOTICE TO USER: Carefully read the following legal agreement. BY
DOWNLOADING, INSTALLING, COPYING OR OTHERWISE USING DATA FILES, AND/OR
SOFTWARE, YOU UNEQUIVOCALLY ACCEPT, AND AGREE TO BE BOUND BY, ALL OF THE
TERMS AND CONDITIONS OF THIS AGREEMENT. IF YOU DO NOT AGREE, DO NOT
DOWNLOAD, INSTALL, COPY, DISTRIBUTE OR USE THE DATA FILES OR SOFTWARE.

Permission is hereby granted, free of charge, to any person obtaining a
copy of data files and any associated documentation (the "Data Files") or
software and any associated documentation (the "Software") to deal in the
Data Files or Software without restriction, including without limitation
the rights to use, copy, modify, merge, publish, distribute, and/or sell
copies of the Data Files or Software, and to permit persons to whom the
Data Files or Software are furnished to do so, provided that either (a)
this copyright and permission notice appear with all copies of the Data
Files or Software, or (b) this copyright and permission notice appear in
associated Documentation.

THE DATA FILES AND SOFTWARE ARE PROVIDED "AS IS", WITHOUT WARRANTY OF ANY
KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT OF
THIRD PARTY RIGHTS.

IN NO EVENT SHALL THE COPYRIGHT HOLDER OR HOLDERS INCLUDED IN THIS NOTICE
BE LIABLE FOR ANY CLAIM, OR ANY SPECIAL INDIRECT OR CONSEQUENTIAL DAMAGES,
OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS,
WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION,
ARISING OUT OF OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THE DATA
FILES OR SOFTWARE.

Except as contained in this notice, the name of a copyright holder shall
not be used in advertising or otherwise to promote the sale, use or other
dealings in these Data Files or Software without prior written
authorization of the copyright holder.
```

## Licenses by path (machine-readable)

`Scripts/check-bundle-licenses.sh`, which `make app` runs on the app it built, reads the block below (from the copy in
the app's `Contents/Resources`). One line per item: its license (an SPDX identifier), then where it is, a path in the
app's `Contents/` (a folder ends in `/`) or `*/NAME`, a file or folder of that name anywhere in it (`*/build/NAME*`: a
file whose name starts so, in a folder of that name), then where it comes from. Every Mach-O binary in the app needs a
line of its own path; one without fails the audit, as does any file a line under the GPL (not the LGPL) covers,
wherever it lands: rime-ice's files, which are the Chinese pack's. A file with the content of one of rime-ice's (any
name) fails too: `Scripts/rime-ice-files.sha256` lists them, and `Scripts/rime-ice-sha256.sh` writes that list from the
release zip the Makefile pins (again when it pins another).

```bundle-licenses
# The app's binaries
FSL-1.1-ALv2   MacOS/AllInOneIME                                 AllInOneIME (this repository)
BSD-3-Clause   Frameworks/librime.1.dylib                        rime/librime 1.16.1
BSD-3-Clause   Frameworks/rime-plugins/librime-lua.dylib         hchunhui/librime-lua (librime's release build; Lua 5.4.8, MIT)
BSD-3-Clause   Frameworks/rime-plugins/librime-octagram.dylib    lotem/librime-octagram (librime's release build)
BSD-3-Clause   Frameworks/rime-plugins/librime-predict.dylib     rime/librime-predict (librime's release build)
# The app's data, by folder
FSL-1.1-ALv2   SharedSupport/rime-lua/allinoneime_removed.lua    AllInOneIME (this repository)
MIT            SharedSupport/rime-lua/aux_code.lua               HowcanoeWang/rime-lua-aux-code
MIT            SharedSupport/rime-aux-code/                      HowcanoeWang/rime-lua-aux-code, gaboolic/moqima-tables; LGPL-3.0: rime/rime-wubi's table
Apache-2.0     SharedSupport/opencc/                             BYVoid/OpenCC (librime's rime-deps)
LGPL-3.0       SharedSupport/rime-zhuyin/                        rime/rime-bopomofo, rime-terra-pinyin, rime-stroke, rime-essay
LGPL-3.0       SharedSupport/rime-wubi/                          rime/rime-wubi
# rime-ice (GPL-3.0): the Chinese language pack's, never the app's. By name, every top-level item of its release zip
# (rime-ice 2026.06.30's full.zip) but its LICENSE (the GPL-3.0's text: rule (c)), and what librime builds from it
# (build/); by content, every file of the zip (Scripts/rime-ice-files.sha256).
GPL-3.0        */rime_ice.schema.yaml                            iDvel/rime-ice
GPL-3.0        */rime_ice.dict.yaml                              iDvel/rime-ice
GPL-3.0        */double_pinyin.schema.yaml                       iDvel/rime-ice
GPL-3.0        */double_pinyin_abc.schema.yaml                   iDvel/rime-ice
GPL-3.0        */double_pinyin_flypy.schema.yaml                 iDvel/rime-ice
GPL-3.0        */double_pinyin_jiajia.schema.yaml                iDvel/rime-ice
GPL-3.0        */double_pinyin_mspy.schema.yaml                  iDvel/rime-ice
GPL-3.0        */double_pinyin_sogou.schema.yaml                 iDvel/rime-ice
GPL-3.0        */double_pinyin_ziguang.schema.yaml               iDvel/rime-ice
GPL-3.0        */t9.schema.yaml                                  iDvel/rime-ice
GPL-3.0        */cn_dicts/                                       iDvel/rime-ice
GPL-3.0        */en_dicts/                                       iDvel/rime-ice
GPL-3.0        */melt_eng.schema.yaml                            iDvel/rime-ice
GPL-3.0        */melt_eng.dict.yaml                              iDvel/rime-ice
GPL-3.0        */radical_pinyin.schema.yaml                      iDvel/rime-ice
GPL-3.0        */radical_pinyin.dict.yaml                        iDvel/rime-ice
GPL-3.0        */default.yaml                                    iDvel/rime-ice
GPL-3.0        */squirrel.yaml                                   iDvel/rime-ice
GPL-3.0        */weasel.yaml                                     iDvel/rime-ice
GPL-3.0        */custom_phrase.txt                               iDvel/rime-ice
GPL-3.0        */symbols_v.yaml                                  iDvel/rime-ice
GPL-3.0        */symbols_caps_v.yaml                             iDvel/rime-ice
GPL-3.0        */opencc/emoji.json                               iDvel/rime-ice (opencc/; librime's own OpenCC data is Apache-2.0)
GPL-3.0        */opencc/emoji.txt                                iDvel/rime-ice (opencc/)
GPL-3.0        */opencc/others.txt                               iDvel/rime-ice (opencc/)
GPL-3.0        */build/rime_ice.*                                built by librime from iDvel/rime-ice
GPL-3.0        */build/melt_eng.*                                built by librime from iDvel/rime-ice
GPL-3.0        */build/radical_pinyin.*                          built by librime from iDvel/rime-ice
GPL-3.0        */build/double_pinyin*                            built by librime from iDvel/rime-ice
GPL-3.0        */build/t9.*                                      built by librime from iDvel/rime-ice
GPL-3.0        */cold_word_drop/                                 iDvel/rime-ice (lua/cold_word_drop)
GPL-3.0        */lunar.db                                        iDvel/rime-ice (lua/lunar.db)
GPL-3.0        */autocap_filter.lua                            iDvel/rime-ice (lua/)
GPL-3.0        */calc_translator.lua                           iDvel/rime-ice (lua/)
GPL-3.0        */cn_en_spacer.lua                              iDvel/rime-ice (lua/)
GPL-3.0        */convert_ar_num_to_zh.lua                      iDvel/rime-ice (lua/)
GPL-3.0        */corrector.lua                                 iDvel/rime-ice (lua/)
GPL-3.0        */date_translator.lua                           iDvel/rime-ice (lua/)
GPL-3.0        */debuger.lua                                   iDvel/rime-ice (lua/)
GPL-3.0        */en_spacer.lua                                 iDvel/rime-ice (lua/)
GPL-3.0        */force_gc.lua                                  iDvel/rime-ice (lua/)
GPL-3.0        */is_in_user_dict.lua                           iDvel/rime-ice (lua/)
GPL-3.0        */long_word_filter.lua                          iDvel/rime-ice (lua/)
GPL-3.0        */lunar.lua                                     iDvel/rime-ice (lua/)
GPL-3.0        */number_translator.lua                         iDvel/rime-ice (lua/)
GPL-3.0        */pin_cand_filter.lua                           iDvel/rime-ice (lua/)
GPL-3.0        */reduce_english_filter.lua                     iDvel/rime-ice (lua/)
GPL-3.0        */search.lua                                    iDvel/rime-ice (lua/)
GPL-3.0        */select_character.lua                          iDvel/rime-ice (lua/)
GPL-3.0        */t9_preedit.lua                                iDvel/rime-ice (lua/)
GPL-3.0        */unicode.lua                                   iDvel/rime-ice (lua/)
GPL-3.0        */uuid.lua                                      iDvel/rime-ice (lua/)
GPL-3.0        */v_filter.lua                                  iDvel/rime-ice (lua/)
```

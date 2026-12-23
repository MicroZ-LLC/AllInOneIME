APP_NAME      := AllInOneIME
CONFIG        ?= release
BUILD_DIR     := build
APP           := $(BUILD_DIR)/$(APP_NAME).app
INSTALL_DIR   := $(HOME)/Library/Input Methods
# The input method installed (Scripts/installed-input-method.sh, as Updater.installedInputMethod finds it): the app in
# INSTALL_DIR with this bundle ID, whatever its folder's name (0.7.2 installed it as AllInOneIME.app; 0.7.1.1's move and
# new installs as AllInOneIME Input.app). A command, run where it's used ($$($(INSTALLED_APP))): the move to this
# identity puts it in place. INSTALLED_OR_NEW: where a new install goes when there is none.
IME_BUNDLE_ID := $(shell /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' Resources/Info.plist)
INSTALLED_APP := Scripts/installed-input-method.sh "$(INSTALL_DIR)" $(IME_BUNDLE_ID)
INSTALLED_OR_NEW := Scripts/installed-input-method.sh --new "$(INSTALL_DIR)" $(IME_BUNDLE_ID)
# Where every version with the earlier system identity (0.7.1.1 and before) installed its input method.
EARLIER_APP   := $(INSTALL_DIR)/$(APP_NAME).app
# Any part of a codesigning identity's name, or its SHA-1 hash; falls back to ad-hoc signing if none matches.
# If several match (two Apple Development certificates, say), the first `security find-identity -v` lists.
# Default: the release's own Developer ID certificate when this Mac has it, so a local build has the same signing
# identity as the shipped one: macOS ties Accessibility and other privacy permissions to it, and a build signed with
# another certificate shows up as a second "AllInOneIME" in System Settings with the permission off. Without it,
# Apple Development as before. Only the project's team's (TEAM_ID): a Mac with another team's Developer ID certificate
# listed first signs with Apple Development too, not with that one (the shipped profile wouldn't fit it).
TEAM_ID := 9SR8N3UD5Y
DEVID_CERT := $(shell Scripts/sign-identity.sh 'Developer ID Application' $(TEAM_ID) 2>/dev/null)
SIGN_IDENTITY ?= $(if $(DEVID_CERT),$(firstword $(DEVID_CERT)),Apple Development)
# That certificate as "HASH NAME" (Scripts/sign-identity.sh), looked up once; signed with by its hash, since
# codesign refuses a name several match.
SIGN_CERT = $(eval SIGN_CERT := $(shell Scripts/sign-identity.sh '$(SIGN_IDENTITY)'))$(SIGN_CERT)
SIGN_HASH = $(firstword $(SIGN_CERT))
# Developer ID signatures get a secure timestamp (from Apple, over the network): notarization needs it.
TIMESTAMP = $(if $(findstring Developer ID,$(SIGN_CERT)),--timestamp)
# A provisioning profile to build the input method with (empty: none, as before): it grants the keychain entitlements
# (Scripts/profile-entitlements.sh), so keys go to the data protection keychain and can sync through iCloud Keychain
# (the core's Sources/AllInOneIMECore/KeySync.swift); without one they stay in the login keychain. A development build opts in
# with `make app PROFILE=<the Development profile, kept outside the repository> SIGN_IDENTITY=<a certificate it lists>`;
# `make dmg` uses the Developer ID one, committed (every shipped copy carries it). A profile that doesn't fit the
# signature makes macOS kill the input method at launch, so it is checked first and the built app is run once after.
# The Developer ID profile is the App ID's of the bundle ID in Resources/Info.plist (AllInOneIME's own system identity
# since 0.7.2, 9SR8N3UD5Y.com.allinoneime.inputmethod.AllInOneIME).
# Signing with the Developer ID certificate (the default when this Mac has it) takes the shipped profile too, so the
# local build matches the shipped one in its keychain entitlements as well.
PROFILE ?= $(if $(findstring Developer ID,$(SIGN_CERT)),$(DIST_PROFILE))
PROFILE_ALL_DEVICES ?= $(if $(findstring Developer ID,$(SIGN_CERT)),1)
DIST_PROFILE ?= Resources/Signing/AllInOneIME-DeveloperID.provisionprofile
# The keychain access groups the entitlements give (one or more, the first the default): KeySync.accessGroup in the core.
# The profile has to allow each (the team's `9SR8N3UD5Y.*` does).
KEYCHAIN_GROUPS := $(TEAM_ID).com.allinoneime.shared
ENTITLEMENTS := $(BUILD_DIR)/AllInOneIME.entitlements
# Architectures to build for; empty: this Mac's. `make dmg` builds for both (DIST_ARCHS).
ARCHS ?=
# More options for `swift build` (`make release-parts`: no other package versions than Package.resolved's).
SWIFT_BUILD_FLAGS ?=
SWIFT_BUILD = swift build -c $(CONFIG)$(if $(SWIFT_BUILD_FLAGS), $(SWIFT_BUILD_FLAGS)) $(foreach arch,$(ARCHS),--arch $(arch))
# The core, the package every platform's shell shares (this one is macOS's): the Core repository
# (MicroZ-LLC/AllInOneIME-Core) at the commit Package.swift pins, in SwiftPM's checkout of it, or the folder a `swift
# package edit allinoneime-core --path <clone>` put in its place (Scripts/core-dir.sh says which; ALLINONEIME_CORE_DIR
# overrides it). Its scripts this Makefile runs (SwiftLint, the size ratchet, the test retry, the hosted runner's skips)
# and its coding and language packs are read from there. Looked up once, by the first rule that uses it.
CORE = $(eval CORE := $(or $(shell Scripts/core-dir.sh),$(error the core's package isn't there: swift package resolve)))$(CORE)

# Level one: official librime release build (BSD-3) and the rime-ice dictionaries (GPL-3.0).
LIBRIME_VERSION := 1.16.1
LIBRIME_TARBALL := rime-de4700e-macOS-universal.tar.bz2
LIBRIME_SHA256  := 147dc220d20bcf2650889c98f943f1792b3c675dbef91f42f9151a216ad2c372
RIME_ICE_TAG    := 2026.06.30
RIME_ICE_ZIP    := rime-ice-$(RIME_ICE_TAG)-full.zip
RIME_ICE_SHA256 := 675d23b070be00e1b800f9a6db033ef98f4493cd5b568ed8aa3b3541769c46ac
# OpenCC's data (Apache-2.0) for Traditional characters (Settings → Input → Chinese → Characters): the conversions the
# app offers and their dictionaries, from librime's own build of its dependencies for the same release. The .ocd2
# format follows the OpenCC linked into librime, so never OpenCC's own releases or master. The t2* ones are Zhuyin's:
# its dictionary is in Traditional characters, made Taiwan's, Hong Kong's or Simplified.
RIME_DEPS_TARBALL := rime-deps-de4700e-macOS-universal.tar.bz2
RIME_DEPS_SHA256  := 087e753056f092f644cc4a470f64ecf2cd9de18e684b220e0588f86f6b91dfcc
OPENCC_FILES      := s2twp.json s2hk.json s2tw.json STPhrases.ocd2 STCharacters.ocd2 TWPhrases.ocd2 TWVariants.ocd2 HKVariants.ocd2 \
                     t2tw.json t2hk.json t2s.json TSPhrases.ocd2 TSCharacters.ocd2

# Zhuyin (Settings → Input → Chinese → Typing), LGPL-3.0, each repository at a pinned commit: rime-bopomofo's
# `bopomofo` schema (the Standard/Daqian keys) and its spelling rules (zhuyin.yaml), the dictionary it types from
# (rime-terra-pinyin's terra_pinyin.dict.yaml), the dictionary its reverse lookup by strokes reads (rime-stroke's) and the
# word list that weighs the words of both (rime-essay's essay.txt). The app carries them (Contents/SharedSupport/
# rime-zhuyin, linked into the Chinese pack: `LanguagePackStore.linkData`), not the pack; librime compiles them where
# Zhuyin is picked (a couple of seconds). Each repository's LICENSE and AUTHORS go with them (rime-zhuyin/<repository>/).
RIME_BOPOMOFO_COMMIT     := 6085c9a38a4a728047862b33d67eee18aa86f3b9
RIME_BOPOMOFO_SHA256     := 5fc0719e8fe9b2eb8aa05c505ffb2b39d972e637951531182dd7d745a83bda51
RIME_TERRA_PINYIN_COMMIT := 723e51bc266cf9464530c1ddedb856aa18e3da34
RIME_TERRA_PINYIN_SHA256 := 34dd53684366f2e6b6598fa019ab68171aaa738da064768fab0d4349530f5841
RIME_STROKE_COMMIT       := 1e8fff9b9494ddec23b0cbc526bcfd8171a6fd48
RIME_STROKE_SHA256       := 1347a57ab4cf269be9b1c49ce50facfe60617207f2780604fe82914070da8a80
RIME_ESSAY_COMMIT        := 054920de4f54c9e5994276a96a4fc2a35cb51aa3
RIME_ESSAY_SHA256        := 3339b40aae91b0216d393aeccc6a8f7daad56a1f3a5e1ffcf464c80690d1b6ce
ZHUYIN_FILES := bopomofo.schema.yaml zhuyin.yaml terra_pinyin.dict.yaml stroke.schema.yaml stroke.dict.yaml essay.txt

# Shape codes (辅助码, Settings → Input → Chinese → Typing: `ShapeCode`): HowcanoeWang/rime-lua-aux-code (MIT) at a pinned
# commit, its filter (lua/aux_code.lua; never its updater, which downloads) and the tables of it the app may carry: 墨奇
# (from gaboolic/moqima-tables, MIT), 鹤形 (the repository's own, MIT) and 五笔 86 (from rime/rime-wubi, LGPL-3.0). Not its
# 自然码 table (copperay/ZRM_Aux-code: no license, "禁止商用"). The app carries them, not the pack: the filter with its
# other Lua (Contents/SharedSupport/rime-lua), the tables in Contents/SharedSupport/rime-aux-code/aux_code, linked into
# the Chinese pack's aux_code file by file (`LanguagePackStore.linkData`, `ShapeCode.appTables`), each source's license
# beside them (rime-aux-code/LICENSE, rime-aux-code/<repository>/), fetched at a pinned commit. Its 仓颉 table
# (AUX_CODE_PACK_TABLE, made from rime/rime-cangjie's cangjie5.dict.yaml, whose header says "License: GPL") is the
# Chinese pack's, with Quick's data (QUICK_DATA), never the app's (owner, 2026-12-05: no file with a GPL header in the
# app).
AUX_CODE_COMMIT := f9780033396f8998697c2a004d40bd543c46308b
AUX_CODE_SHA256 := 863cda2fe0266af8af3d66a06ebd00a1d65f3bf6a3945ae386d29ba5cf40b762
AUX_CODE_TABLES := moqi_aux_code.txt flypy_full.txt wubi86-code.txt
AUX_CODE_PACK_TABLE := cangjie5_quick_code.txt
MOQIMA_TABLES_COMMIT := 6d8ba8f1c57466f358e682baefe11bbd0fe389ab
RIME_WUBI_COMMIT     := 152a0d3f3efe40cae216d1e3b338242446848d07
RIME_CANGJIE_COMMIT  := fcb3d7dd94ac1304663d575727d24d8107f6b082
RIME_WUBI_LICENSE_SHA256 := da7eabb7bafdf7d3ae5e9f223aa5bdc1eece45ac569dc21b3b037520b4464768
RIME_WUBI_AUTHORS_SHA256 := 4e4ca0e3ae6763a7cd5913f92c3b28091a7ec97d5cf4fc96c8f1a294e43f2839

# Wubi 86 (Settings → Input → Chinese → Typing), LGPL-3.0: rime-wubi's `wubi86` schema and its dictionary, unmodified, at
# the commit the shape codes' table is from (RIME_WUBI_COMMIT), each file checked against its sha256, LICENSE and AUTHORS
# beside them (the same files as the table's). The app carries them (Contents/SharedSupport/rime-wubi, linked into the
# Chinese pack: `LanguagePackStore.linkData`), not the pack; librime compiles them where Wubi is picked (a couple of
# seconds). What the schema takes from other repositories (rime-prelude's punctuation, rime-pinyin-simp's dictionary for
# its reverse lookup after "z") its patch takes from rime-ice's data instead (`PinyinScheme.ownPatch`): nothing more.
WUBI_FILES := wubi86.schema.yaml wubi86.dict.yaml
RIME_WUBI_SCHEMA_SHA256 := cdb5aac1a9aa071552d5fdffdfe5a6618b429b19358b8b1e003130e835d5a166
RIME_WUBI_DICT_SHA256   := f833d86b72341fe82e069a425b6625f29ef85f1bc0f34f6fb7975fe514888b5a

# Quick (速成, Settings → Common → Chinese typing), LGPL-3.0: rime-quick's `quick5` schema, its dictionary and the
# characters that dictionary adds (quick5.supplement), and rime-cangjie's Cangjie table it imports
# (cangjie5.base.dict.yaml, at the commit the shape codes' table is from: RIME_CANGJIE_COMMIT), unmodified, each file
# checked against its sha256. The table's header says "License: GPL" while rime-cangjie's LICENSE is the LGPL-3.0
# (THIRD_PARTY_NOTICES.md says so): they are the Chinese pack's (its top, librime's shared data, since its 1.1.0), never
# the app's (owner, 2026-12-05: no file with a GPL header in the app), with the Cangjie shape codes' table
# (aux_code/AUX_CODE_PACK_TABLE), which is made from rime-cangjie's too. librime compiles them where Quick is picked (a
# couple of seconds), their words weighed by rime-essay's essay.txt (Zhuyin's data, the app's). Each repository's
# LICENSE and AUTHORS go with them (rime-quick/<repository>/ in the pack). What the schema takes from other repositories
# (luna_pinyin's dictionary for its reverse lookup after "`") its patch takes from rime-ice's data instead
# (`PinyinScheme.ownPatch`): nothing more.
RIME_QUICK_COMMIT := 207d1efcc0dc9574510b61be861544edcf993736
QUICK_FILES := quick5.schema.yaml quick5.dict.yaml quick5.supplement.dict.yaml cangjie5.base.dict.yaml
RIME_QUICK_SCHEMA_SHA256     := f890706cde4776e2fdc800cf1d7ba40f24a33d33ae814fd03564dc5f773b82ed
RIME_QUICK_DICT_SHA256       := 47dee37657c75afce60b3c65e650dbcbd4df39e4a7aecba7153ab56649632cd0
RIME_QUICK_SUPPLEMENT_SHA256 := c7e38622084f4be1c64a240f64e41ec5571da22563e60ea14028945e3f76a4b7
RIME_QUICK_LICENSE_SHA256    := da7eabb7bafdf7d3ae5e9f223aa5bdc1eece45ac569dc21b3b037520b4464768
RIME_QUICK_AUTHORS_SHA256    := b6b8569734aa9f2363bfad23d4f848ca88aee2aca8e592188202eca52676f5c0
RIME_CANGJIE_BASE_SHA256     := 0b7a801720bbf04cea06c55577c159e2e67b9bbb763bf00026a8520497772799
RIME_CANGJIE_LICENSE_SHA256  := da7eabb7bafdf7d3ae5e9f223aa5bdc1eece45ac569dc21b3b037520b4464768
RIME_CANGJIE_AUTHORS_SHA256  := fdc15be409ae8776d516385da6f9e021b49f98fa58d3c610c11227f0d8ba35bb

# Where they go, ThirdParty: $ALLINONEIME_THIRDPARTY if it is set (an absolute path, a folder several checkouts share,
# say), else ThirdParty here. The one setting: Package.swift (librime's folder), the Rime tests (rime-ice's data) and
# Scripts/stage-dmg-files.sh read the same variable, in the environment or on make's command line (make passes it on). DEPS is
# only its value here, not a setting of its own.
override DEPS := $(or $(ALLINONEIME_THIRDPARTY),ThirdParty)
RIME_DIST  := $(DEPS)/librime/dist
RIME_LIB   := $(RIME_DIST)/lib/librime.1.dylib
RIME_DATA  := $(DEPS)/rime-data
RIME_BUILT := $(RIME_DATA)/build/rime_ice.table.bin
# The settings RIME_DATA was built with. A checkout gives every file a new time, so the copy here changes only with the
# content: a folder that several checkouts share is not built again by each of them.
RIME_CUSTOM := $(DEPS)/rime-default.custom.yaml
OPENCC_DATA := $(DEPS)/opencc
# The last of them: a folder from before one was added is unpacked again.
OPENCC_BUILT := $(OPENCC_DATA)/$(lastword $(OPENCC_FILES))
ZHUYIN_DATA  := $(DEPS)/rime-zhuyin
ZHUYIN_BUILT := $(RIME_DATA)/bopomofo.schema.yaml
WUBI_DATA  := $(DEPS)/rime-wubi
WUBI_BUILT := $(RIME_DATA)/wubi86.dict.yaml
QUICK_DATA  := $(DEPS)/rime-quick
# The Cangjie shape codes' table, the last file of the Chinese pack's own data (a folder from before it had it, Quick's
# alone as the app carried it, is made again).
QUICK_BUILT := $(QUICK_DATA)/aux_code/$(AUX_CODE_PACK_TABLE)
# The shape codes' (its sources' licenses last).
AUX_CODE_DATA  := $(DEPS)/rime-aux-code
AUX_CODE_BUILT := $(AUX_CODE_DATA)/rime-wubi/AUTHORS

# The Chinese language pack (the core's Sources/AllInOneIMECore/LanguagePack.swift): rime-ice's data, prebuilt, and, since
# 1.1.0, rime-ice's Lua scripts and lunar database (its lua/, rime-ice's LICENSE beside them: GPL-3.0, never the app's
# since 0.7.7), Quick's data and the Cangjie shape codes' table (QUICK_DATA: what has a GPL header, or only goes with it).
# The app ships English only; users download the pack in Settings → Input.
# Its archive is a release asset of the language library repository (MicroZ-LLC/AllInOneIME-languages), listed in
# its signed packs.json. PACK_MIN_APP: the first app version that reads this pack's layout (its own aux_code folder and
# lua/, the app's tables and Lua linked in file by file); an earlier one refuses a pack with lua/, and links aux_code
# whole (it would keep the pack's folder and lose the Moqi, Xiaohe and Wubi tables), so the library offers it 1.0.0 still.
PACK_ID      := zh-pinyin
PACK_VERSION := 1.1.0
PACK_MIN_APP := 0.7.7
PACK_NAME    := $(PACK_ID)-$(PACK_VERSION)
PACK         := $(BUILD_DIR)/packs/$(PACK_NAME).tar.xz
PACK_URL     := https://github.com/MicroZ-LLC/AllInOneIME-languages/releases/download/$(PACK_NAME)/$(PACK_NAME).tar.xz
# Korean and Hindi: their tables, kept in the core's repository (its LanguagePacks/<id>/), the same way.
KO_PACK      := $(BUILD_DIR)/packs/ko-hangul-1.0.0.tar.xz
HI_PACK      := $(BUILD_DIR)/packs/hi-phonetic-1.0.0.tar.xz
PACK_RELEASES := https://github.com/MicroZ-LLC/AllInOneIME-languages/releases/download

.PHONY: FORCE test-screen test-pack all deps pack packs coding-packs install-pack build app settings-app installer-bundle installer-app strings strings-check release-parts release-parts-apps release-parts-check dmg update-zip update-manifest update-test test test-mac lint lint-local no-comments pr-rules pipeline-check lint-baseline swiftlint ratchet core-pin core-resolved changelog-check scope-check check icon install uninstall cli status selftest electron-harness screenshots panel-images site-images realtest realtest-build realtest-run realtest-when-unlocked realtest-cancel clean distclean

all: app

deps: $(RIME_LIB) $(RIME_BUILT) $(OPENCC_BUILT) $(ZHUYIN_BUILT) $(WUBI_BUILT) $(QUICK_BUILT) $(AUX_CODE_BUILT)

$(RIME_LIB):
	mkdir -p $(DEPS)
	[ -f $(DEPS)/$(LIBRIME_TARBALL) ] || curl -fsSL -o $(DEPS)/$(LIBRIME_TARBALL) \
		https://github.com/rime/librime/releases/download/$(LIBRIME_VERSION)/$(LIBRIME_TARBALL)
	echo "$(LIBRIME_SHA256)  $(DEPS)/$(LIBRIME_TARBALL)" | shasum -a 256 -c -
	rm -rf $(DEPS)/librime && mkdir -p $(DEPS)/librime
	tar xjf $(DEPS)/$(LIBRIME_TARBALL) -C $(DEPS)/librime
	touch $@

$(RIME_CUSTOM): FORCE
	mkdir -p $(DEPS)
	cmp -s Resources/rime/default.custom.yaml $@ || cp Resources/rime/default.custom.yaml $@

# Unpacks rime-ice and prebuilds its dictionaries, so deployment on the user's machine is quick. It is made in a folder
# beside RIME_DATA, with what Zhuyin and Wubi had put there, and swapped in at the end: a test that reads RIME_DATA
# while another checkout builds it never finds it empty.
$(RIME_BUILT): $(RIME_LIB) $(RIME_CUSTOM)
	[ -f $(DEPS)/$(RIME_ICE_ZIP) ] || curl -fsSL -o $(DEPS)/$(RIME_ICE_ZIP) \
		https://github.com/iDvel/rime-ice/releases/download/$(RIME_ICE_TAG)/full.zip
	echo "$(RIME_ICE_SHA256)  $(DEPS)/$(RIME_ICE_ZIP)" | shasum -a 256 -c -
	rm -rf $(RIME_DATA).new && mkdir -p $(RIME_DATA).new
	unzip -q $(DEPS)/$(RIME_ICE_ZIP) -d $(RIME_DATA).new
	cp Resources/rime/default.custom.yaml $(RIME_DATA).new/
	DYLD_LIBRARY_PATH="$(abspath $(RIME_DIST))/lib" $(RIME_DIST)/bin/rime_deployer --build \
		$(RIME_DATA).new $(RIME_DATA).new $(RIME_DATA).new/build > $(DEPS)/rime-prebuild.log 2>&1
	rm -f $(RIME_DATA).new/user.yaml $(RIME_DATA).new/installation.yaml
	rm -rf $(RIME_DATA).new/*.userdb
	test -f $(RIME_DATA).new/build/$(@F)
	for file in $(addprefix $(ZHUYIN_DATA)/,$(ZHUYIN_FILES)) $(addprefix $(WUBI_DATA)/,$(WUBI_FILES)); do \
		[ ! -f "$$file" ] || cp -p "$$file" $(RIME_DATA).new/ || exit 1; done
	rm -rf $(RIME_DATA).old
	[ ! -e $(RIME_DATA) ] || mv $(RIME_DATA) $(RIME_DATA).old
	mv $(RIME_DATA).new $(RIME_DATA)
	rm -rf $(RIME_DATA).old
	test -f $@

# $(call zhuyin-repo,NAME,COMMIT,SHA256,FILES): rime/NAME's archive at COMMIT, checked; its FILES into ZHUYIN_DATA, its
# LICENSE and AUTHORS into ZHUYIN_DATA/NAME.
define zhuyin-repo
	[ -f $(DEPS)/$(1)-$(2).tar.gz ] || curl -fsSL -o $(DEPS)/$(1)-$(2).tar.gz https://github.com/rime/$(1)/archive/$(2).tar.gz
	echo "$(3)  $(DEPS)/$(1)-$(2).tar.gz" | shasum -a 256 -c -
	mkdir -p $(ZHUYIN_DATA)/$(1)
	tar xzf $(DEPS)/$(1)-$(2).tar.gz -C $(ZHUYIN_DATA) --strip-components 1 $(addprefix $(1)-$(2)/,$(4))
	tar xzf $(DEPS)/$(1)-$(2).tar.gz -C $(ZHUYIN_DATA)/$(1) --strip-components 1 $(1)-$(2)/LICENSE $(1)-$(2)/AUTHORS
endef

# Zhuyin's data in ZHUYIN_DATA, as the app carries it, and beside rime-ice's, where the Rime tests and the self-test read
# it (`make pack` leaves it out).
$(ZHUYIN_BUILT): $(RIME_BUILT)
	rm -rf $(ZHUYIN_DATA) && mkdir -p $(ZHUYIN_DATA)
	$(call zhuyin-repo,rime-bopomofo,$(RIME_BOPOMOFO_COMMIT),$(RIME_BOPOMOFO_SHA256),bopomofo.schema.yaml zhuyin.yaml)
	$(call zhuyin-repo,rime-terra-pinyin,$(RIME_TERRA_PINYIN_COMMIT),$(RIME_TERRA_PINYIN_SHA256),terra_pinyin.dict.yaml)
	$(call zhuyin-repo,rime-stroke,$(RIME_STROKE_COMMIT),$(RIME_STROKE_SHA256),stroke.schema.yaml stroke.dict.yaml)
	$(call zhuyin-repo,rime-essay,$(RIME_ESSAY_COMMIT),$(RIME_ESSAY_SHA256),essay.txt)
	cp $(addprefix $(ZHUYIN_DATA)/,$(ZHUYIN_FILES)) $(RIME_DATA)/

# $(call raw-file,OWNER/NAME,COMMIT,FILE,SHA256,FOLDER): FILE of the repository at COMMIT (downloaded once, into DEPS),
# checked, into FOLDER.
define raw-file
	mkdir -p $(5)
	[ -f $(DEPS)/$(notdir $(1))-$(2)-$(3) ] || curl -fsSL -o $(DEPS)/$(notdir $(1))-$(2)-$(3) \
		https://raw.githubusercontent.com/$(1)/$(2)/$(3)
	echo "$(4)  $(DEPS)/$(notdir $(1))-$(2)-$(3)" | shasum -a 256 -c -
	cp $(DEPS)/$(notdir $(1))-$(2)-$(3) $(5)/$(3)
endef

# $(call aux-code-license,OWNER/NAME,COMMIT,FILE,SHA256): FILE of the repository at COMMIT, checked, into
# AUX_CODE_DATA/NAME.
aux-code-license = $(call raw-file,$(1),$(2),$(3),$(4),$(AUX_CODE_DATA)/$(notdir $(1)))

# Wubi's data in WUBI_DATA, as the app carries it, and beside rime-ice's, where the Rime tests and the self-test read it
# (`make pack` leaves it out).
$(WUBI_BUILT): $(RIME_BUILT)
	rm -rf $(WUBI_DATA) && mkdir -p $(WUBI_DATA)
	$(call raw-file,rime/rime-wubi,$(RIME_WUBI_COMMIT),wubi86.schema.yaml,$(RIME_WUBI_SCHEMA_SHA256),$(WUBI_DATA))
	$(call raw-file,rime/rime-wubi,$(RIME_WUBI_COMMIT),wubi86.dict.yaml,$(RIME_WUBI_DICT_SHA256),$(WUBI_DATA))
	$(call raw-file,rime/rime-wubi,$(RIME_WUBI_COMMIT),LICENSE,$(RIME_WUBI_LICENSE_SHA256),$(WUBI_DATA))
	$(call raw-file,rime/rime-wubi,$(RIME_WUBI_COMMIT),AUTHORS,$(RIME_WUBI_AUTHORS_SHA256),$(WUBI_DATA))
	cp $(addprefix $(WUBI_DATA)/,$(WUBI_FILES)) $(RIME_DATA)/

# The Chinese pack's own data beyond rime-ice's in QUICK_DATA, as the pack has it: Quick's (each repository's LICENSE
# and AUTHORS in a folder of its name) and the Cangjie shape codes' table (aux_code/, as rime-lua-aux-code's archive has
# it). Never put in RIME_DATA: `make pack` merges the two in a folder of its own (PACK_DATA), and the Rime tests read it
# here.
$(QUICK_BUILT): $(AUX_CODE_BUILT)
	rm -rf $(QUICK_DATA) && mkdir -p $(QUICK_DATA)
	$(call raw-file,rime/rime-quick,$(RIME_QUICK_COMMIT),quick5.schema.yaml,$(RIME_QUICK_SCHEMA_SHA256),$(QUICK_DATA))
	$(call raw-file,rime/rime-quick,$(RIME_QUICK_COMMIT),quick5.dict.yaml,$(RIME_QUICK_DICT_SHA256),$(QUICK_DATA))
	$(call raw-file,rime/rime-quick,$(RIME_QUICK_COMMIT),quick5.supplement.dict.yaml,$(RIME_QUICK_SUPPLEMENT_SHA256),$(QUICK_DATA))
	$(call raw-file,rime/rime-quick,$(RIME_QUICK_COMMIT),LICENSE,$(RIME_QUICK_LICENSE_SHA256),$(QUICK_DATA)/rime-quick)
	$(call raw-file,rime/rime-quick,$(RIME_QUICK_COMMIT),AUTHORS,$(RIME_QUICK_AUTHORS_SHA256),$(QUICK_DATA)/rime-quick)
	$(call raw-file,rime/rime-cangjie,$(RIME_CANGJIE_COMMIT),cangjie5.base.dict.yaml,$(RIME_CANGJIE_BASE_SHA256),$(QUICK_DATA))
	$(call raw-file,rime/rime-cangjie,$(RIME_CANGJIE_COMMIT),LICENSE,$(RIME_CANGJIE_LICENSE_SHA256),$(QUICK_DATA)/rime-cangjie)
	$(call raw-file,rime/rime-cangjie,$(RIME_CANGJIE_COMMIT),AUTHORS,$(RIME_CANGJIE_AUTHORS_SHA256),$(QUICK_DATA)/rime-cangjie)
	mkdir -p $(QUICK_DATA)/aux_code
	cp $(AUX_CODE_DATA)/aux_code/$(AUX_CODE_PACK_TABLE) $(QUICK_DATA)/aux_code/
	touch $@

# The shape codes' filter and tables in AUX_CODE_DATA (lua/aux_code.lua, aux_code/*.txt), the Rime tests' folder of
# them; the app takes its own (AUX_CODE_TABLES) by name, the Chinese pack the Cangjie table (QUICK_BUILT). Its sources'
# licenses last (AUX_CODE_BUILT), but rime-cangjie's, which go with the pack's.
$(AUX_CODE_BUILT):
	mkdir -p $(DEPS)
	[ -f $(DEPS)/rime-lua-aux-code-$(AUX_CODE_COMMIT).tar.gz ] || curl -fsSL -o $(DEPS)/rime-lua-aux-code-$(AUX_CODE_COMMIT).tar.gz \
		https://github.com/HowcanoeWang/rime-lua-aux-code/archive/$(AUX_CODE_COMMIT).tar.gz
	echo "$(AUX_CODE_SHA256)  $(DEPS)/rime-lua-aux-code-$(AUX_CODE_COMMIT).tar.gz" | shasum -a 256 -c -
	rm -rf $(AUX_CODE_DATA) && mkdir -p $(AUX_CODE_DATA)
	tar xzf $(DEPS)/rime-lua-aux-code-$(AUX_CODE_COMMIT).tar.gz -C $(AUX_CODE_DATA) --strip-components 1 \
		$(addprefix rime-lua-aux-code-$(AUX_CODE_COMMIT)/,LICENSE lua/aux_code.lua $(addprefix aux_code/,$(AUX_CODE_TABLES) $(AUX_CODE_PACK_TABLE)))
	$(call aux-code-license,gaboolic/moqima-tables,$(MOQIMA_TABLES_COMMIT),LICENSE,38df95976ee2af13c6782bbddbb6048d5a4ac0496505591a1e3abfcac3a430cc)
	$(call aux-code-license,rime/rime-wubi,$(RIME_WUBI_COMMIT),LICENSE,$(RIME_WUBI_LICENSE_SHA256))
	$(call aux-code-license,rime/rime-wubi,$(RIME_WUBI_COMMIT),AUTHORS,$(RIME_WUBI_AUTHORS_SHA256))

# Only the OpenCC files the app uses (ChineseCharacters.openCCFiles in the core), out of the asset's share/opencc.
$(OPENCC_BUILT):
	mkdir -p $(DEPS)
	[ -f $(DEPS)/$(RIME_DEPS_TARBALL) ] || curl -fsSL -o $(DEPS)/$(RIME_DEPS_TARBALL) \
		https://github.com/rime/librime/releases/download/$(LIBRIME_VERSION)/$(RIME_DEPS_TARBALL)
	echo "$(RIME_DEPS_SHA256)  $(DEPS)/$(RIME_DEPS_TARBALL)" | shasum -a 256 -c -
	rm -rf $(OPENCC_DATA) && mkdir -p $(OPENCC_DATA)
	tar xjf $(DEPS)/$(RIME_DEPS_TARBALL) -C $(OPENCC_DATA) --strip-components 2 $(addprefix share/opencc/,$(OPENCC_FILES))
	touch $@

build: deps
	$(SWIFT_BUILD) --product $(APP_NAME)

# The core's resources (the core's Package.swift: AllInOneIMECore's RedactionWords.txt), in the bundle SwiftPM builds
# beside the binary ("<the core's package name>_<target>", whether the core comes by URL or from a folder). The input method carries it in Contents/Resources, where the core
# looks (CoreResources); without it no English word would be known and far more taken for a key, so `app` fails instead.
CORE_RESOURCES := AllInOneIME-Core_AllInOneIMECore.bundle

# The interface text in languages other than Simplified Chinese and English (those two are in the code): two String
# Catalogs, the core's (its Resources/Localizable.xcstrings, in the Core repository) and the app's own text's
# (Resources/), merged into one (a key in both fails) and compiled by Xcode's xcstringstool into
# <code>.lproj/Localizable.strings (and .stringsdict), which go into the input method, AllInOneIME Settings and the
# installer. The English text is the key (`tr` in AllInOneIMEText). `make strings` adds this package's new texts to its
# catalog, with the core's catalog as the base (the core's Strings plugin, run here, reads the core's sources and catalog
# from its checkout); `make strings-check`, part of `make lint` and `make test-mac`, fails when one is missing, a
# language lacks a translation, or a key is in both catalogs (text whose code moved to the core: the core's PR adds it
# to the core's catalog with its translations, and this one drops it). The core's own catalog and the keys' names are
# the Core repository's `make strings`. The built tables are made again when what they come from changed (this
# catalog, the core's in the folder the build uses, which may be an edited clone, and the pin): a hash of those is
# written beside them ($(STRINGS_BUILD).inputs) only once they are built, so a run that failed midway leaves nothing
# that looks current.
STRINGS        := Resources/Localizable.xcstrings
STRINGS_MERGED := $(BUILD_DIR)/Localizable.xcstrings
STRINGS_BUILD  := $(BUILD_DIR)/strings
# --disable-sandbox: in SwiftPM's plugin sandbox, macOS 27.2 never answers the plugin's first folder listing (its
# Core Services lookup waits for ever: make test-mac hung on the Mac mini runners, 2026-12-13). The plugin is ours.
SWIFT_PLUGIN   := --disable-sandbox --allow-writing-to-package-directory
STRINGS_TOOL   := swift package $(SWIFT_PLUGIN) strings

$(STRINGS_BUILD): FORCE
	@catalog="$(CORE)/Resources/Localizable.xcstrings"; \
	test -s "$$catalog" || { echo "error: no $$catalog (the core's catalog)" >&2; exit 1; }; \
	inputs=$$(cat "$(STRINGS)" Package.resolved "$$catalog" | shasum -a 256 | cut -d' ' -f1) || exit; \
	if [ -d "$@" ] && [ "$$(cat "$@.inputs" 2>/dev/null)" = "$$inputs" ]; then echo "$@: up to date"; exit 0; fi; \
	set -x; rm -rf "$@" "$@.inputs" && mkdir -p "$@" \
	&& $(STRINGS_TOOL) --merge "$(STRINGS_MERGED)" \
	&& xcrun xcstringstool compile "$(STRINGS_MERGED)" --output-directory "$@" \
	&& echo "$$inputs" > "$@.inputs"

strings:
	$(STRINGS_TOOL)

strings-check:
	$(STRINGS_TOOL) --check

app: build $(STRINGS_BUILD) Resources/icon.tiff Resources/panel-icon.tiff Resources/AppIcon.icns Resources/user-guide.md
	rm -rf "$(APP)"
	mkdir -p "$(APP)/Contents/MacOS" "$(APP)/Contents/Resources" "$(APP)/Contents/Frameworks" "$(APP)/Contents/SharedSupport"
	cp "$$($(SWIFT_BUILD) --show-bin-path)/$(APP_NAME)" "$(APP)/Contents/MacOS/$(APP_NAME)"
	ditto "$$($(SWIFT_BUILD) --show-bin-path)/$(CORE_RESOURCES)" "$(APP)/Contents/Resources/$(CORE_RESOURCES)"
	test -s "$(APP)/Contents/Resources/$(CORE_RESOURCES)/Contents/Resources/RedactionWords.txt"
	test -s "$(APP)/Contents/Resources/$(CORE_RESOURCES)/Contents/Resources/NamedGlyphs.txt"
	test -s "$(APP)/Contents/Resources/$(CORE_RESOURCES)/Contents/Resources/NamedGlyphsOwn.txt"
	Scripts/check-weak-links.sh "$(APP)/Contents/MacOS/$(APP_NAME)"
	Scripts/strip-rpaths.sh "$(APP)/Contents/MacOS/$(APP_NAME)"
	cp Resources/Info.plist "$(APP)/Contents/Info.plist"
	# The licenses travel with the binaries (librime's BSD license asks for its notice). The user guide is what @question
	# reads for a question about AllInOneIME (UserGuide in the core).
	cp Resources/icon.tiff Resources/panel-icon.tiff Resources/AppIcon.icns Resources/user-guide.md LICENSE THIRD_PARTY_NOTICES.md \
		"$(APP)/Contents/Resources/"
	# The GPL-3.0's text, which the LGPL-3.0 of Zhuyin's and Wubi's data asks to go with it (a license document: nothing
	# in the app is GPL; Scripts/check-bundle-licenses.sh allows this one copy).
	mkdir -p "$(APP)/Contents/Resources/licenses" && cp Resources/licenses/GPL-3.0.txt "$(APP)/Contents/Resources/licenses/"
	# The logos of Settings → AI's choices (made from the SVGs beside them: Scripts/make-ai-logos.swift).
	mkdir -p "$(APP)/Contents/Resources/AILogos" && cp Resources/AILogos/*.pdf "$(APP)/Contents/Resources/AILogos/"
	for lang in en zh-Hans; do \
		mkdir -p "$(APP)/Contents/Resources/$$lang.lproj" && \
		cp "Resources/$$lang.lproj/InfoPlist.strings" "$(APP)/Contents/Resources/$$lang.lproj/"; \
	done
	ditto "$(STRINGS_BUILD)" "$(APP)/Contents/Resources"
	printf 'APPL????' > "$(APP)/Contents/PkgInfo"
	cp $(RIME_LIB) "$(APP)/Contents/Frameworks/"
	cp -R $(RIME_DIST)/lib/rime-plugins "$(APP)/Contents/Frameworks/"
	# The app's own Lua alone (`LanguagePackStore.appLua`), linked into the Chinese pack's lua/ file by file: our filter of
	# the candidates removed (lua_filter@*allinoneime_removed, which rime_ice.custom.yaml adds) and the shape codes'
	# filter (MIT), unmodified. Nothing of rime-ice's (its Lua scripts and lunar.db, GPL-3.0, are the pack's since its
	# 1.1.0). The shape codes' tables in rime-aux-code (linked into the Chinese pack, `LanguagePackStore.linkData`), with
	# each source's license; the notices are in THIRD_PARTY_NOTICES.md. The tables by name: never the Cangjie one, the
	# pack's, which a ThirdParty from before may still have.
	mkdir -p "$(APP)/Contents/SharedSupport/rime-lua"
	cp Resources/rime/lua/allinoneime_removed.lua "$(APP)/Contents/SharedSupport/rime-lua/"
	cp $(AUX_CODE_DATA)/lua/aux_code.lua "$(APP)/Contents/SharedSupport/rime-lua/"
	mkdir -p "$(APP)/Contents/SharedSupport/rime-aux-code/aux_code"
	cp $(addprefix $(AUX_CODE_DATA)/aux_code/,$(AUX_CODE_TABLES)) "$(APP)/Contents/SharedSupport/rime-aux-code/aux_code/"
	for item in LICENSE moqima-tables rime-wubi; do \
		ditto "$(AUX_CODE_DATA)/$$item" "$(APP)/Contents/SharedSupport/rime-aux-code/$$item" || exit 1; \
	done
	# OpenCC's data for Traditional characters, with librime (its .ocd2 format is the linked OpenCC's), not in the pack;
	# its Apache-2.0 notice is in THIRD_PARTY_NOTICES.md.
	mkdir -p "$(APP)/Contents/SharedSupport/opencc"
	cp $(addprefix $(OPENCC_DATA)/,$(OPENCC_FILES)) "$(APP)/Contents/SharedSupport/opencc/"
	# Zhuyin's data (LGPL-3.0, each repository's LICENSE and AUTHORS in a folder of its name), linked into the Chinese
	# pack (`LanguagePackStore.linkData`); its notice is in THIRD_PARTY_NOTICES.md.
	ditto $(ZHUYIN_DATA) "$(APP)/Contents/SharedSupport/rime-zhuyin"
	# Wubi's (LGPL-3.0, rime-wubi's LICENSE and AUTHORS beside), the same way. Not Quick's: the Chinese pack's (QUICK_DATA).
	ditto $(WUBI_DATA) "$(APP)/Contents/SharedSupport/rime-wubi"
	# Hardened runtime: library validation then only loads code signed by the same team, and
	# DYLD_* injection is ignored. Ad-hoc signing (no identity) can't use it. The entitlements
	# allow, under the hardened runtime, microphone access (voice input), Apple events (Terminal for
	# @agent, Notes for @note, Messages for @imessage), EventKit's Reminders (@reminder) and Contacts
	# (@imessage); the installer and `make dmg` ship this same build. They are signed as plain XML
	# (the file's comments dropped), as notarization wants them.
	plutil -convert xml1 -o "$(ENTITLEMENTS)" Resources/AllInOneIME.entitlements
	# With a profile: its three entitlements added (once it's checked against the signature), and the profile
	# embedded before signing, so that the signature seals it.
	@if [ -n "$(PROFILE)" ]; then \
		Scripts/profile-entitlements.sh "$(PROFILE)" "$(SIGN_HASH)" "$(APP)/Contents/Info.plist" "$(KEYCHAIN_GROUPS)" \
			"$(ENTITLEMENTS)" $(if $(PROFILE_ALL_DEVICES),--all-devices) && \
		cp "$(PROFILE)" "$(APP)/Contents/embedded.provisionprofile"; \
	fi
	if [ -n "$(SIGN_HASH)" ]; then \
		codesign --force --options runtime $(TIMESTAMP) --sign $(SIGN_HASH) "$(APP)"/Contents/Frameworks/rime-plugins/*.dylib \
			"$(APP)/Contents/Frameworks/librime.1.dylib" && \
		codesign --force --options runtime $(TIMESTAMP) --entitlements "$(ENTITLEMENTS)" \
			$(if $(PROFILE),--generate-entitlement-der) --sign $(SIGN_HASH) "$(APP)"; \
	else \
		echo "warning: no '$(SIGN_IDENTITY)' signing identity; ad-hoc signing without hardened runtime"; \
		codesign --force --sign - "$(APP)"/Contents/Frameworks/rime-plugins/*.dylib "$(APP)/Contents/Frameworks/librime.1.dylib" && \
		codesign --force --sign - "$(APP)"; \
	fi
	codesign --verify --strict --deep "$(APP)"
	# With a profile: the signature carries the keychain entitlements (without them the keys of every user who had them
	# synced or moved would seem gone), and macOS has to let it run (a profile that doesn't fit gets it killed at launch):
	# this Mac's slice, and on Apple silicon the x86_64 one too (`make dmg`'s universal build) when Rosetta is there.
	@if [ -n "$(PROFILE)" ]; then \
		codesign -d --entitlements - --xml "$(APP)" 2>/dev/null | grep -q '<key>keychain-access-groups</key>' \
			|| { echo "error: $(APP) is signed without the keychain-access-groups entitlement" >&2; exit 1; }; \
		version=$$("$(APP)/Contents/MacOS/$(APP_NAME)" --version) && echo "launch check: $(APP_NAME) $$version runs" \
			|| { echo "error: $(APP) doesn't start with the profile; macOS killed it?" >&2; exit 1; }; \
		if [ "$$(uname -m)" = arm64 ] && lipo -archs "$(APP)/Contents/MacOS/$(APP_NAME)" | grep -qw x86_64; then \
			if arch -x86_64 /usr/bin/true 2>/dev/null; then \
				version=$$(arch -x86_64 "$(APP)/Contents/MacOS/$(APP_NAME)" --version) \
					&& echo "launch check: $(APP_NAME) $$version runs as x86_64 (Rosetta)" \
					|| { echo "error: $(APP)'s x86_64 slice doesn't start with the profile; macOS killed it?" >&2; exit 1; }; \
			else \
				echo "launch check: the x86_64 slice not run (no Rosetta on this Mac)"; \
			fi; \
		fi; \
	fi
	# The whole app, last: nothing GPL in it (THIRD_PARTY_NOTICES.md's list; the owner, 2026-12-05). A GPL file stops
	# the build here, and `make install` and `make dmg` with it.
	Scripts/check-bundle-licenses.sh "$(APP)"
	@echo "Built $(APP)"

# Both icons come from the 1024 px artwork Resources/AppIcon.png: the app icon (input method and
# settings launcher) and the menu-bar template icon.
Resources/icon.tiff: Scripts/make-icon.swift Resources/AppIcon.png
	swift Scripts/make-icon.swift Resources/AppIcon.png $@

Resources/panel-icon.tiff: Scripts/make-icon.swift Resources/AppIcon.png
	swift Scripts/make-icon.swift Resources/AppIcon.png $@ bare

Resources/AppIcon.icns: Scripts/make-app-icon.swift Resources/AppIcon.png
	swift Scripts/make-app-icon.swift Resources/AppIcon.png $@

icon:
	swift Scripts/make-icon.swift Resources/AppIcon.png Resources/icon.tiff
	swift Scripts/make-icon.swift Resources/AppIcon.png Resources/panel-icon.tiff bare
	swift Scripts/make-app-icon.swift Resources/AppIcon.png Resources/AppIcon.icns

# AllInOneIME Settings (「AllInOneIME 设置」): launcher app for ~/Applications (Spotlight / Launchpad /
# Finder) that opens the input method's settings window. macOS shows no options for third-party input
# methods in System Settings. Finder shows its name in the system language (Settings-*.lproj).
SETTINGS_NAME := AllInOneIME Settings
SETTINGS_APP  := $(BUILD_DIR)/$(SETTINGS_NAME).app
USER_APPS     := $(HOME)/Applications

LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

settings-app: $(STRINGS_BUILD) Resources/AppIcon.icns
	$(SWIFT_BUILD) --product AllInOneIMESettings
	rm -rf "$(SETTINGS_APP)"
	mkdir -p "$(SETTINGS_APP)/Contents/MacOS" "$(SETTINGS_APP)/Contents/Resources"
	cp "$$($(SWIFT_BUILD) --show-bin-path)/AllInOneIMESettings" "$(SETTINGS_APP)/Contents/MacOS/AllInOneIMESettings"
	Scripts/strip-rpaths.sh "$(SETTINGS_APP)/Contents/MacOS/AllInOneIMESettings"
	cp Resources/Settings-Info.plist "$(SETTINGS_APP)/Contents/Info.plist"
	cp Resources/AppIcon.icns "$(SETTINGS_APP)/Contents/Resources/AppIcon.icns"
	for lang in en zh-Hans; do \
		mkdir -p "$(SETTINGS_APP)/Contents/Resources/$$lang.lproj" && \
		cp "Resources/Settings-$$lang.lproj/InfoPlist.strings" "$(SETTINGS_APP)/Contents/Resources/$$lang.lproj/"; \
	done
	ditto "$(STRINGS_BUILD)" "$(SETTINGS_APP)/Contents/Resources"
	printf 'APPL????' > "$(SETTINGS_APP)/Contents/PkgInfo"
	if [ -n "$(SIGN_HASH)" ]; then \
		codesign --force --options runtime $(TIMESTAMP) --sign $(SIGN_HASH) "$(SETTINGS_APP)"; \
	else \
		codesign --force --sign - "$(SETTINGS_APP)"; \
	fi
	codesign --verify --strict "$(SETTINGS_APP)"

# 「安装 AllInOneIME」 (Install AllInOneIME): the installer on the release disk image. Both apps go in
# as one zip archive, which it unpacks into place like `make install` (Sources/AllInOneIMEInstaller).
# They are moved into the archive, not copied: build/ keeps no second AllInOneIME.app (same bundle
# ID) for macOS to launch instead of the installed one. Stored uncompressed: the disk image
# compresses it better. Without this Mac's extended attributes and ACLs.
INSTALLER_NAME := Install AllInOneIME
INSTALLER_APP  := $(BUILD_DIR)/$(INSTALLER_NAME).app
PAYLOAD_DIR    := $(BUILD_DIR)/payload

# The installer without the two apps, not signed yet, for `installer-app` and `release-parts`; PAYLOAD_DIR is there,
# empty, for the apps.
installer-bundle: app settings-app $(STRINGS_BUILD)
	$(SWIFT_BUILD) --product AllInOneIMEInstaller
	rm -rf "$(INSTALLER_APP)" "$(PAYLOAD_DIR)"
	mkdir -p "$(INSTALLER_APP)/Contents/MacOS" "$(INSTALLER_APP)/Contents/Resources" "$(PAYLOAD_DIR)"
	cp "$$($(SWIFT_BUILD) --show-bin-path)/AllInOneIMEInstaller" "$(INSTALLER_APP)/Contents/MacOS/AllInOneIMEInstaller"
	Scripts/check-weak-links.sh "$(INSTALLER_APP)/Contents/MacOS/AllInOneIMEInstaller"
	Scripts/strip-rpaths.sh "$(INSTALLER_APP)/Contents/MacOS/AllInOneIMEInstaller"
	cp Resources/Installer-Info.plist "$(INSTALLER_APP)/Contents/Info.plist"
	cp Resources/AppIcon.icns "$(INSTALLER_APP)/Contents/Resources/AppIcon.icns"
	for lang in en zh-Hans; do \
		mkdir -p "$(INSTALLER_APP)/Contents/Resources/$$lang.lproj" && \
		cp "Resources/Installer-$$lang.lproj/InfoPlist.strings" "$(INSTALLER_APP)/Contents/Resources/$$lang.lproj/"; \
	done
	ditto "$(STRINGS_BUILD)" "$(INSTALLER_APP)/Contents/Resources"
	printf 'APPL????' > "$(INSTALLER_APP)/Contents/PkgInfo"

define sign-installer
	if [ -n "$(SIGN_HASH)" ]; then \
		codesign --force --options runtime $(TIMESTAMP) --sign $(SIGN_HASH) "$(INSTALLER_APP)"; \
	else \
		codesign --force --sign - "$(INSTALLER_APP)"; \
	fi
	codesign --verify --strict "$(INSTALLER_APP)"
endef

installer-app: installer-bundle
	mv "$(APP)" "$(SETTINGS_APP)" "$(PAYLOAD_DIR)/"
	ditto -c -k --norsrc --noextattr --noacl --zlibCompressionLevel 0 "$(PAYLOAD_DIR)" "$(INSTALLER_APP)/Contents/Resources/Payload.zip"
	rm -rf "$(PAYLOAD_DIR)"
	$(sign-installer)
	@echo "Built $(INSTALLER_APP)"

# The release: build/AllInOneIME-<version>.dmg and its .sha256, with the installer (universal: Apple
# silicon and Intel), a read-me and the licenses (Scripts/make-dmg.sh). Signed with DIST_IDENTITY, a
# Developer ID Application certificate, if the keychain has one, else ad-hoc; then macOS asks users
# to allow the installer once (System Settings → Privacy & Security → Open Anyway). NOTARY_PROFILE,
# a keychain profile saved with `xcrun notarytool store-credentials`, also notarizes and staples it.
VERSION        := $(shell /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
DMG            := $(BUILD_DIR)/$(APP_NAME)-$(VERSION).dmg
DIST_IDENTITY  ?= Developer ID Application
DIST_ARCHS     ?= arm64 x86_64
NOTARY_PROFILE ?=

dmg:
	@# A release without the profile would have no keychain entitlements: every key moved to (or synced through) the
	@# data protection keychain by an earlier one would seem gone.
	@[ -n "$(DIST_PROFILE)" ] || { echo "error: make dmg needs DIST_PROFILE (the Developer ID provisioning profile)" >&2; exit 1; }
	$(MAKE) installer-app SIGN_IDENTITY="$(DIST_IDENTITY)" ARCHS="$(DIST_ARCHS)" PROFILE="$(DIST_PROFILE)" PROFILE_ALL_DEVICES=1
	Scripts/make-dmg.sh "$(INSTALLER_APP)" "$(DMG)" "$(APP_NAME) $(VERSION)" "$(DIST_IDENTITY)" "$(NOTARY_PROFILE)"
	$(MAKE) update-zip

# What the release pipeline (MicroZ-LLC/AllInOneIME-release: its scripts/build.sh) builds, then signs and ships, into
# PARTS_DIR (a new or empty folder), and nothing else there: payload/ with the two apps, installer/ with the installer
# without its Payload.zip (the pipeline makes that of the signed apps), and dmg-stage/ with the disk image's other
# files. Universal and signed ad hoc, so nothing is launched. The input method gets the provisioning profile
# (DIST_PROFILE) after its signature, which then no longer verifies: the pipeline signs the app again. The packages have
# to be resolved first (`swift package resolve`). The apps are moved there, not copied: build/ keeps none. Remove
# PARTS_DIR when done with it: macOS may start the input method in it instead of the installed one.
# Scripts/check-release-parts.sh PARTS_DIR checks what is there.
PARTS_DIR ?=

release-parts:
	@[ -n "$(PARTS_DIR)" ] || { echo "error: make release-parts needs PARTS_DIR=<a new or empty folder>" >&2; exit 1; }
	@[ -f "$(DIST_PROFILE)" ] || { echo "error: make release-parts needs DIST_PROFILE (the Developer ID provisioning profile)" >&2; exit 1; }
	@if [ -e "$(PARTS_DIR)" ] || [ -L "$(PARTS_DIR)" ]; then \
		[ -d "$(PARTS_DIR)" ] && files=$$(ls -A "$(PARTS_DIR)") && [ -z "$$files" ] \
			|| { echo "error: $(PARTS_DIR) is there already, and isn't an empty folder" >&2; exit 1; }; \
	fi
	$(MAKE) release-parts-apps SIGN_IDENTITY= PROFILE= ARCHS="$(DIST_ARCHS)" SWIFT_BUILD_FLAGS=--disable-automatic-resolution
	mkdir -p "$(PARTS_DIR)/payload" "$(PARTS_DIR)/installer" "$(PARTS_DIR)/dmg-stage"
	mv "$(APP)" "$(SETTINGS_APP)" "$(PARTS_DIR)/payload/"
	mv "$(INSTALLER_APP)" "$(PARTS_DIR)/installer/"
	cp "$(DIST_PROFILE)" "$(PARTS_DIR)/payload/$(APP_NAME).app/Contents/embedded.provisionprofile"
	Scripts/stage-dmg-files.sh "$(PARTS_DIR)/dmg-stage"
	@echo "Built $(PARTS_DIR)"

# release-parts's three apps, in build/ (a make of its own, for its settings).
release-parts-apps: installer-bundle
	rmdir "$(PAYLOAD_DIR)"
	$(sign-installer)

# The in-app update (Settings → About → Update): build/AllInOneIME-<version>-update.zip, the same two apps as the
# disk image's installer (its Payload.zip), compressed for the download. A release asset next to the disk image;
# `make update-manifest` signs its manifest. Unpacked for a moment to compress it, then removed: build/ keeps no
# second AllInOneIME.app.
UPDATE_ZIP := $(BUILD_DIR)/$(APP_NAME)-$(VERSION)-update.zip

update-zip:
	@test -f "$(INSTALLER_APP)/Contents/Resources/Payload.zip" || { echo "error: no $(INSTALLER_APP); run make dmg"; exit 1; }
	rm -rf "$(PAYLOAD_DIR)" "$(UPDATE_ZIP)" && mkdir -p "$(PAYLOAD_DIR)"
	ditto -x -k "$(INSTALLER_APP)/Contents/Resources/Payload.zip" "$(PAYLOAD_DIR)"
	ditto -c -k --norsrc --noextattr --noacl "$(PAYLOAD_DIR)" "$(UPDATE_ZIP)"
	rm -rf "$(PAYLOAD_DIR)"
	@echo "Built $(UPDATE_ZIP) ($$(du -h "$(UPDATE_ZIP)" | cut -f1 | tr -d ' '))"

# For a release made by hand (README: Releasing a version; the release pipeline makes its own manifest):
# the website's public/update-v2.json and update-v2.json.sig (MicroZ-LLC/AllInOneIME-site, checked out at SITE_DIR:
# beside this repository unless you say otherwise): the update manifest (Scripts/build-update-manifest.swift), signed
# with the releases' key from the login keychain, for the update archive as uploaded to the v<version> release on GitHub.
# 0.7.1 and later read it. update.json (and .sig), which the versions before 0.7.1 read, is left as it is: it names 0.7.1
# for good (they install no other bundle IDs than theirs), which moves AllInOneIME to its own system identity, and then
# updates from update-v2.json.
# Its summary, in a sentence or two each: make update-manifest UPDATE_SUMMARY_EN="…" UPDATE_SUMMARY_ZH="…"
# A staged release adds UPDATE_SHARE=25 (1 to 100, the percentage of Macs that install it by themselves): running the
# target again with a larger number raises it later, and leaving it out means everyone.
# Commit it there, and push it once the release's assets download: a push to that repository's main deploys the site,
# and the apps check it once a day.
SITE_DIR ?= ../AllInOneIME-site
RELEASE_DOWNLOADS := https://github.com/MicroZ-LLC/AllInOneIME/releases/download/v$(VERSION)
UPDATE_SUMMARY_EN ?=
UPDATE_SUMMARY_ZH ?=
UPDATE_SHARE ?=

# The updater end to end against a temporary install and a test server on 127.0.0.1 (Scripts/test-update.sh):
# never the installed app, nothing registered. Offline: the apps are signed ad hoc (no signing identity, so no
# timestamp from Apple's server and no provisioning profile), as the test's "new version" is: the updater takes an
# update only from the team that signed the running app, and an ad-hoc build has none. CI runs it on the Mac mini when a
# change touches the updater or how the apps are built (Scripts/test-scope.sh's `update`), and on each push to a
# release branch (quality.yml). The apps it built are removed afterwards, whether it passed or failed: macOS may start a
# second copy of the input method's bundle ID left in build/ instead of the installed one (why `install` moves it).
update-test:
	$(MAKE) app settings-app SIGN_IDENTITY= PROFILE=
	@status=0; Scripts/test-update.sh "$(BUILD_DIR)" || status=$$?; \
		rm -rf "$(APP)" "$(SETTINGS_APP)"; \
		exit $$status

update-manifest:
	@test -f "$(UPDATE_ZIP)" || { echo "error: no $(UPDATE_ZIP); run make dmg"; exit 1; }
	@test -d "$(SITE_DIR)/public" || { echo "error: no $(SITE_DIR)/public; check out MicroZ-LLC/AllInOneIME-site there, or set SITE_DIR"; exit 1; }
	swift Scripts/build-update-manifest.swift --out "$(SITE_DIR)/public" --zip "$(UPDATE_ZIP)" \
		--url "$(RELEASE_DOWNLOADS)/$(notdir $(UPDATE_ZIP))" \
		--notes "https://github.com/MicroZ-LLC/AllInOneIME/releases/tag/v$(VERSION)" \
		--summary-en "$(UPDATE_SUMMARY_EN)" --summary-zh "$(UPDATE_SUMMARY_ZH)" $(if $(UPDATE_SHARE),--share "$(UPDATE_SHARE)")

# The tests: `make test` is `make test-mac`, the macOS shell's, which CI runs on the Mac mini when the change can affect
# it (quality.yml, Scripts/test-scope.sh). The core's own tests, its build for iOS and its portability guards are the
# Core repository's (its `make test` and `make lint`, run by its own Quality gate on GitHub's machines); `make test-mac`
# runs only those of the core's tests that need this package's input method, or the Mac mini, against the pinned core.
# The tests never read this Mac's AWS files: a test whose settings pick Bedrock (the default provider, which autocomplete
# now asks) without stubbing the credentials would otherwise send a real, billed request.
TEST_AWS := AWS_CONFIG_FILE=/nonexistent/aws-config AWS_SHARED_CREDENTIALS_FILE=/nonexistent/aws-credentials
# The tests run on Swift's plain global queues instead of its cooperative pool. That pool has one thread per core and
# adds none when one waits, and many tests wait on theirs: for a session's work (`FakeHost.settle`), for a child process,
# for the input method compiled into one (this package's issue suites, eight of them, each for the whole compile), so the
# other tests stood still until one of those ended (a git call's 1 s timeout measured 15 s). GCD's queues start another
# thread when one waits. (The core's Scripts/test.sh, which runs its tests in its repository, sets these too.)
TEST_THREADS := SWIFT_DEBUG_CONCURRENCY_ENABLE_COOPERATIVE_QUEUES=0
# At most 32 tests at a time (Swift Testing's experimental setting; a toolchain without it ignores it). Those queues have
# 64 threads in all (macOS' kern.wq_max_constrained_threads), and a test whose body waits holds one: with every test
# started at once, the waiting ones held all 64 (the issue suites' compiles, a static compile waited for by each test of
# its suite), and what the others wait for on those queues (a session's work, a process's end) waited too: a job queued
# waited 15 s to start, and the tests that wait for one failed (SpotlightDatesTests, PanelPointerTests, a child's
# compile timed out). Half of them leaves the rest for that work, and the runs are no slower for it (this package's
# tests 3.6 min instead of 4-5 on the Mac mini; the core's, with another suite and 24 busy loops alongside, 4.3 instead
# of 5.3).
TEST_THREADS += SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH=32
# The login shell is read once per test process (ShellEnvironment.login): on a loaded Mac (two CI runners on one) it
# can take past the input method's 10 s, which left the tests that read it with nothing. `swift test` gives it 60 s;
# selftest, screenshots and install run the input method's binary with its own 10 s.
TEST_THREADS += ALLINONEIME_LOGIN_SHELL_TIMEOUT=60
# Each `swift test` with a TMPDIR of its own, removed when it ends (Scripts/test-tmpdir.sh), for what reads it (swiftc,
# the shell's children); the tests remove what they put in FileManager's temporary directory (TestScratch).
TEST_TMP := Scripts/test-tmpdir.sh
# A test that failed is run again once, alone and one at a time (the core's Scripts/retry-failed-tests.sh): one that
# passes then failed under the machine's load (CI's timeouts), and is named as flaky (a GitHub warning) instead of
# failing.
TEST_RETRY = "$(CORE)/Scripts/retry-failed-tests.sh"
# Where the core's tests are built: a folder of this checkout's, never the core's checkout (SwiftPM's, which stays as
# it was resolved; CI keeps .build between runs).
CORE_TESTS_BUILD := $(CURDIR)/.build/core-tests

test: test-mac

# The macOS shell's tests: the input method's debug build, then the core's tests that run it as their child process
# (Scripts/core-tests-with-app.sh) and those GitHub's hosted runner is too slow for (the core's
# Scripts/hosted-runner-skips.txt: the Core repository's CI skips them; checked to name those tests and no others), from
# the pinned core (its checkout, built in CORE_TESTS_BUILD), then this package's tests (rime-ice's data is there after
# `make deps`: a Rime test without it fails, not skips), told where the core is (ALLINONEIME_CORE_DIR: the tests that
# read its files, Tests/AllInOneIMEMacTests/CoreCheckout.swift). This package's tests run even when the core's fail.
# First of all Scripts/held-modifiers.swift: a modifier key that stands as pressed on this Mac (left so by an earlier
# run) makes about ninety tests fail, so it is let go, or the run ends at once and says which key it is.
test-mac: deps strings-check
	swift Scripts/held-modifiers.swift
	python3 -B -m unittest Scripts/test_changelog.py
	swift build --product $(APP_NAME)
	@bin=$$(swift build --show-bin-path) || { echo "test-mac: swift build --show-bin-path failed" >&2; exit 1; }; \
	binary="$$bin/$(APP_NAME)"; \
	[ -f "$$binary" ] && [ -x "$$binary" ] || { echo "test-mac: no input method at $$binary to run the core's tests with" >&2; exit 1; }; \
	with_app=$$(Scripts/core-tests-with-app.sh "$(CORE)") || exit; \
	hosted=$$($(TEST_TMP) "$(CORE)/Scripts/hosted-runner-skips.sh" --check --package-path "$(CORE)" --scratch-path "$(CORE_TESTS_BUILD)") || exit; status=0; \
	$(TEST_AWS) $(TEST_THREADS) ALLINONEIME_TEST_BINARY="$$binary" $(TEST_TMP) $(TEST_RETRY) swift test --package-path "$(CORE)" --scratch-path "$(CORE_TESTS_BUILD)" --filter "$$with_app|$$hosted" || status=$$?; \
	$(TEST_AWS) $(TEST_THREADS) ALLINONEIME_CORE_DIR="$(CORE)" ALLINONEIME_REQUIRE_RIME_DATA=1 $(TEST_TMP) $(TEST_RETRY) swift test $(if $(TEST_SKIP),--skip "$(TEST_SKIP)") || exit; \
	exit $$status

# The tests that need windows really drawn on screen (Scripts/on-screen-tests.txt), alone: on an unlocked Mac, when CI
# skipped them because the Mac mini's screen was locked (TEST_SKIP, a regular expression of test names).
test-screen: deps
	$(TEST_AWS) $(TEST_THREADS) ALLINONEIME_REQUIRE_RIME_DATA=1 $(TEST_TMP) swift test --filter "$$(paste -sd'|' - < Scripts/on-screen-tests.txt)"

# A language pack from a library, installed and typed with (Scripts/test-pack.sh): the languages repository runs it at
# release tags before it publishes a pack. PACK_LIBRARY: the library's address; PACK_KEY: its public key, base64.
test-pack: deps
	$(TEST_AWS) $(TEST_THREADS) Scripts/test-pack.sh "$(PACK_LIBRARY)" "$(PACK_KEY)" "$(PACK_ID)" "$(ZHUYIN_FILES)" "$(WUBI_FILES)"

# The static checks, the gate every change passes before it merges (AGENTS.md; CI's quality.yml runs it on each PR):
# SwiftLint's rules (.swiftlint.yml) and the size ratchet (Scripts/oversized-files.txt), both against this repository's
# baselines so that only new problems fail, run by the core's copies of their scripts (Scripts/swiftlint.sh, which pins
# SwiftLint's version, and Scripts/check-ratchet.sh, in the Core repository: one copy of each); the string tables; the
# changelog's fragments (changes/, Scripts/changelog.py); which test jobs a change runs in CI (Scripts/test-scope.sh,
# against its table: Scripts/test-scope-test.sh); what `make release-parts` leaves where, with fake build tools
# (Scripts/release-parts-test.sh); no Swift comment but a tool directive (Scripts/check-no-comments.py, after
# its own tests); the agent pipeline's own tests (.github/agent/test_pipeline*.py: who
# gets a token, the issue's digest, the artifact and bundles it publishes and those it refuses, the branches and PRs it
# never replaces, what it puts back, and its workflows' permissions; offline);
# the core's pin (Scripts/check-core-pin.sh, after its own test: the pinned commit is on the Core repository's release
# branch, and never moves back; needs the network), after core-resolved (Scripts/core-resolved.sh: Package.swift and
# Package.resolved agree before SwiftPM reads them, resolving changes neither, and the core's checkout is at the pin,
# unchanged), which runs first: every other rule here runs the core's scripts from that checkout.
# LINT_BASE=<a branch> (CI: the PR's base) also fails when a baseline went up or the pin moved back since it, or a
# changelog's unreleased section was edited by hand. CORE_PIN_BASE=<a commit> (CI: a push's previous commit) is the
# base of the pin's alone; with neither, core-pin compares with origin/<the branch it goes into>, as last fetched. `make lint-baseline` lowers the baselines after a fix. `make check`
# is everything a PR has to pass: lint, then test. The core's own lint is the Core repository's.
# `make lint-local` is lint without the pinned part (core-resolved, core-pin), which refuses an edited core: what the
# agent pipeline runs after its agents (the pin is the pipeline's: no agent changes it).
lint: core-resolved core-pin lint-local

lint-local: swiftlint ratchet strings-check changelog-check scope-check release-parts-check no-comments pr-rules pipeline-check

swiftlint:
	"$(CORE)/Scripts/swiftlint.sh"

ratchet:
	"$(CORE)/Scripts/check-ratchet.sh" $(if $(LINT_BASE),--base $(LINT_BASE)) Sources

core-pin:
	Scripts/check-core-pin-test.sh
	Scripts/check-core-pin.sh $(if $(CORE_PIN_BASE),--base $(CORE_PIN_BASE),$(if $(LINT_BASE),--base $(LINT_BASE)))

core-resolved:
	Scripts/core-resolved.sh

changelog-check:
	python3 Scripts/changelog.py check $(if $(LINT_BASE),--base $(LINT_BASE))

scope-check:
	Scripts/test-scope-test.sh

release-parts-check:
	Scripts/release-parts-test.sh

no-comments:
	python3 -B Scripts/check-no-comments.py --check
	python3 -B Scripts/test_check_no_comments.py

pr-rules:
	python3 -B Scripts/test_check_pr_rules.py
	python3 -B Scripts/test_ci_checkout.py
	python3 -B Scripts/test_ci_workflows.py
	python3 -B Scripts/test_mac_build_lock.py
	python3 -B .github/review/test_review.py

pipeline-check:
	python3 -B .github/agent/test_pipeline.py
	python3 -B .github/agent/test_pipeline_security.py
	python3 -B .github/agent/test_pipeline_workflows.py
	python3 -B .github/agent/test_pipeline_v1.py
	python3 -B .github/agent/test_pipeline_v1_publish.py
	python3 -B .github/agent/test_pipeline_v1_workflows.py

lint-baseline:
	"$(CORE)/Scripts/swiftlint.sh" --write-baseline
	"$(CORE)/Scripts/check-ratchet.sh" --update Sources

check: lint test

# The Chinese pack's data as the pack has it, in this checkout's build folder: rime-ice's (RIME_DATA, cloned: on APFS
# it takes no room: its lua/, the scripts and lunar.db, with rime-ice's LICENSE put beside them) with the pack's own
# (QUICK_DATA) over it. Made anew each time, never in RIME_DATA itself: a ThirdParty several checkouts share
# (ALLINONEIME_THIRDPARTY) is read by other branches too, whose `make pack` takes RIME_DATA as it is (a 1.0.x pack must
# not get Quick's data).
PACK_DATA := $(BUILD_DIR)/packs/$(PACK_ID)-data
define pack-data
	rm -rf $(PACK_DATA) && mkdir -p $(dir $(PACK_DATA))
	cp -cR $(RIME_DATA) $(PACK_DATA)
	cp $(RIME_DATA)/LICENSE $(PACK_DATA)/lua/LICENSE
	ditto $(QUICK_DATA) $(PACK_DATA)
endef

# build/packs/zh-pinyin-<version>.tar.xz, its .sha256, and its packs.json entry (.json) for
# Scripts/build-packs-index.swift: rime-ice's data and Lua (lua/) with the pack's own beside it (PACK_DATA), not the
# app's Zhuyin and Wubi data. The minimum app version is PACK_MIN_APP.
pack: $(RIME_BUILT) $(QUICK_BUILT)
	$(pack-data)
	EXCLUDE="$(ZHUYIN_FILES) $(WUBI_FILES)" Scripts/make-language-pack.sh $(PACK_DATA) $(PACK_ID) $(PACK_VERSION) $(PACK_MIN_APP) "rime-ice $(RIME_ICE_TAG)" "$(PACK_URL)" $(PACK)

# Every pack: Chinese, Korean, Hindi.
packs: pack $(KO_PACK) $(HI_PACK)

# The coding language packs (the core's CodingPacks/, the Code input's: Settings → Input), each one JSON file: build/coding-packs/
# <language>-<version>.json, a release asset of the language library like the input languages' packs, and its entry for
# the signed coding-packs.json (.json.entry; `swift Scripts/build-packs-index.swift --coding OUT_DIR
# build/coding-packs/*.entry`). The minimum app version is this one.
CODING_PACKS_DIR := $(BUILD_DIR)/coding-packs
coding-packs:
	rm -rf $(CODING_PACKS_DIR) && mkdir -p $(CODING_PACKS_DIR)
	for pack in "$(CORE)"/CodingPacks/*.json; do \
		language=$$(/usr/bin/plutil -extract language raw "$$pack") && version=$$(/usr/bin/plutil -extract version raw "$$pack") \
		&& title=$$(/usr/bin/plutil -extract title raw "$$pack") && name="$$language-$$version" \
		&& cp "$$pack" "$(CODING_PACKS_DIR)/$$name.json" \
		&& sha=$$(shasum -a 256 "$$pack" | cut -d' ' -f1) && size=$$(stat -f %z "$$pack") \
		&& printf '{"language":"%s","minAppVersion":"%s","sha256":"%s","size":%s,"title":"%s","url":"%s","version":"%s"}\n' \
			"$$language" "$(VERSION)" "$$sha" "$$size" "$$title" "$(PACK_RELEASES)/coding-$$name/$$name.json" "$$version" \
			> "$(CODING_PACKS_DIR)/$$name.json.entry" \
		&& echo "Built $(CODING_PACKS_DIR)/$$name.json ($$size bytes), sha256 $$sha" || exit 1; \
	done

# The Korean and Hindi packs, from the core's LanguagePacks/<id>/ (in the folder the build uses): its table has to be
# there and not empty, or the rule fails. Made again when the folder's content changed or the archive is gone (a hash
# of the folder is written beside the archive, OUT.source, only once it is built): not each time, since an archive
# made again has another SHA-256 than the one published for its version.
# $(call language-pack,ID,TABLE)
define language-pack
	@data="$(CORE)/LanguagePacks/$(1)"; \
	test -s "$$data/$(2)" || { echo "error: no $$data/$(2), or it is empty (the core's $(1) table)" >&2; exit 1; }; \
	source=$$(cd "$$data" && find . -type f -print | LC_ALL=C sort | xargs shasum -a 256 | shasum -a 256 | cut -d' ' -f1) || exit; \
	if [ -f "$@" ] && [ "$$(cat "$@.source" 2>/dev/null)" = "$$source" ]; then echo "$@: up to date"; exit 0; fi; \
	rm -f "$@.source" \
	&& Scripts/make-language-pack.sh "$$data" $(1) 1.0.0 $(VERSION) "AllInOneIME" "$(PACK_RELEASES)/$(1)-1.0.0/$(1)-1.0.0.tar.xz" "$@" \
	&& echo "$$source" > "$@.source"
endef

$(KO_PACK): FORCE
	$(call language-pack,ko-hangul,hangul.json)

$(HI_PACK): FORCE
	$(call language-pack,hi-phonetic,hindi.json)

# The Chinese pack from this checkout's data, into the installed input method's packs folder, without a
# download (a developer's Mac before the pack is published).
install-pack: $(RIME_BUILT) $(QUICK_BUILT)
	$(pack-data)
	"$$($(INSTALLED_APP))/Contents/MacOS/$(APP_NAME)" --adopt-pack "$(abspath $(PACK_DATA))" $(PACK_VERSION)

# Stops the running IME (macOS relaunches it on next use), replaces the bundle, registers it
# (--register also keeps it in the user's input sources, so Ctrl+Space reaches it).
# The bundle is moved, not copied: macOS launches input methods by bundle ID, and with a second
# copy left in build/ it may start that one instead of the installed one. It goes where the input method is installed
# (an install keeps its folder), or to INSTALL_DIR/AllInOneIME Input.app, a path no version with the earlier identity had.
# An installed copy with another bundle ID (0.7.1.1 and earlier: the old system identity, in EARLIER_APP) isn't just
# replaced: its settings and keys would stay with it. 0.7.1 and 0.7.1.1 move themselves to this identity
# (`--migrate-identity` with these two apps, which they put in place, as the installer has them do); an earlier version
# can't, and the install stops: update it first (AllInOneIME Settings → About → Update), or `make uninstall` first and
# enter the saved API keys again.
install: app settings-app
	@ours=$$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$(APP)/Contents/Info.plist"); \
	theirs=$$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$(EARLIER_APP)/Contents/Info.plist" 2>/dev/null || true); \
	if ! $(INSTALLED_APP) >/dev/null && [ -n "$$theirs" ] && [ "$$theirs" != "$$ours" ]; then \
		[ "$$("$(EARLIER_APP)/Contents/MacOS/$(APP_NAME)" --migrate-identity --check 2>/dev/null)" = "migrate-identity: 1" ] || { \
			echo "error: the installed AllInOneIME has another system identity and can't move to this one: update it first (AllInOneIME Settings → About → Update), or run make uninstall first (the saved API keys must be entered again)" >&2; \
			exit 1; }; \
		"$(EARLIER_APP)/Contents/MacOS/$(APP_NAME)" --migrate-identity "$(abspath $(APP))" || exit 1; \
	fi
	@pkill -x $(APP_NAME) || true
	mkdir -p "$(INSTALL_DIR)"
	# Unless the move to this identity put them in place already.
	@if [ -d "$(APP)" ]; then installed=$$($(INSTALLED_OR_NEW)) && rm -rf "$$installed" && mv "$(APP)" "$$installed"; fi
	mkdir -p "$(USER_APPS)"
	@if [ -d "$(SETTINGS_APP)" ]; then rm -rf "$(USER_APPS)/$(SETTINGS_NAME).app" && mv "$(SETTINGS_APP)" "$(USER_APPS)/"; fi
	@installed=$$($(INSTALLED_APP)) || { echo "error: no input method in $(INSTALL_DIR)" >&2; exit 1; }; \
		echo "installed:   $$installed"; \
		"$(LSREGISTER)" -f "$$installed" "$(USER_APPS)/$(SETTINGS_NAME).app" && "$$installed/Contents/MacOS/$(APP_NAME)" --register
	# Started again here, not left to macOS: it starts an input method when a text field connects to it, and the
	# fields already connected to the one stopped above may not until the focus or the input source changes (keys
	# go nowhere meanwhile). In the background (-g); it is the installed copy (the build was moved there).
	@pgrep -x -U "$$(id -u)" $(APP_NAME) >/dev/null || open -g "$$($(INSTALLED_APP))"
	@for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -x -U "$$(id -u)" $(APP_NAME) >/dev/null && break; sleep 0.5; done; \
		pid=$$(pgrep -x -U "$$(id -u)" $(APP_NAME)) && echo "running:     pid $$pid" || echo "warning: $(APP_NAME) isn't running; switch to it once (Ctrl+Space)"

# Every copy of the input method with this bundle ID in INSTALL_DIR, whatever its folder's name, and AllInOneIME Settings.
uninstall:
	-"$$($(INSTALLED_APP))/Contents/MacOS/$(APP_NAME)" --disable
	@pkill -x $(APP_NAME) || true
	@while installed=$$($(INSTALLED_APP)); do echo "rm -rf \"$$installed\""; rm -rf "$$installed" || exit 1; done
	rm -rf "$(USER_APPS)/$(SETTINGS_NAME).app"

status:
	"$$($(INSTALLED_APP))/Contents/MacOS/$(APP_NAME)" --status

# Drives the input controller (real Rime engine on this checkout's data, live Bedrock call) with a fake text field.
# ELECTRON_HARNESS: the Electron harness's folder (`make electron-harness`), run by the self-test too; without it, those
# checks are skipped (what the harness recorded is played anyway). The self-test's exit status: 0 when every check ran
# and passed, 1 when one failed, 2 when none failed but some were skipped or couldn't run (a locked screen, secure input,
# no Bedrock credentials, no Electron harness, no on-device model, the app run on a Mac without this checkout and no
# ALLINONEIME_SOURCE_ROOT naming one): 2 isn't a pass, and fails this target (and
# `screenshots`) as 1 does, saying which. Its last line, SELFTEST-RESULT {...}, has the counts and the outcome as JSON.
# The core's folder (CORE: what the self-test reads of the core that the app doesn't carry, the GitHub plugin and a
# coding pack) goes to it as ALLINONEIME_CORE_DIR.
OUT ?= /tmp/allinoneime-selftest
ELECTRON_HARNESS ?=
selftest: app
	@status=0; $(if $(ELECTRON_HARNESS),ALLINONEIME_ELECTRON_HARNESS="$(abspath $(ELECTRON_HARNESS))") ALLINONEIME_CORE_DIR="$(CORE)" \
		"$(APP)/Contents/MacOS/$(APP_NAME)" --selftest "$(OUT)" --rime-data "$(abspath $(RIME_DATA))" || status=$$?; \
	case $$status in \
		0) ;; \
		2) echo "selftest: incomplete (exit 2): no check failed, but some were skipped or couldn't run" >&2 ;; \
		*) echo "selftest: failed (exit $$status)" >&2 ;; \
	esac; \
	exit $$status

# The Electron harness (Scripts/electron-harness/): a composer like Slack's and a textarea in a pinned Electron, and a
# probe that drives its window and logs what reaches the input method (Sources/AllInOneIME/ElectronSelfTest.swift). In
# build/electron-harness; npm downloads Electron (needs Node and the network). Then
# `make selftest ELECTRON_HARNESS=build/electron-harness`.
ELECTRON_HARNESS_DIR := $(BUILD_DIR)/electron-harness
electron-harness:
	mkdir -p $(ELECTRON_HARNESS_DIR)
	cp Scripts/electron-harness/package.json Scripts/electron-harness/package-lock.json Scripts/electron-harness/main.js \
		Scripts/electron-harness/index.html $(ELECTRON_HARNESS_DIR)/
	cd $(ELECTRON_HARNESS_DIR) && npm ci --no-audit --no-fund && node node_modules/electron/install.js
	clang -dynamiclib -fobjc-arc -framework AppKit -framework Carbon -o $(ELECTRON_HARNESS_DIR)/libprobe.dylib \
		Scripts/electron-harness/probe.m

# README images, rendered by the self-test (needs a working Bedrock setup): docs/ with the Chinese
# interface and captions, docs/en/ with the English ones (the same states, rendered in English).
screenshots: selftest
	swift Scripts/make-readme-images.swift "$(OUT)" docs
	swift Scripts/make-readme-images.swift "$(OUT)" docs/en en

# The menu bar panel drawn offscreen over a colorful backdrop, its glass that backdrop blurred, with sample data:
# docs/panel-glass.png, docs/panel-swipe.png (a row swiped open); then on screen, frosted glass over a colorful window:
# docs/candidates-glass.png (the candidate panel), docs/candidates-horizontal.png (in a row), docs/language-menu.png
# (Settings → General's interface language menu, open) and docs/note-save-to-menu.png (@note's Save to menu, open; the
# release notes show them cropped), and docs/en/ in English. Run it with CFFIXED_USER_HOME set to a sample home, so the
# Plugins page lists none of your plugins. Shows windows for a few seconds; needs the screen unlocked.
# The website's pictures are site-images' (below), which writes into the website's own repository.
panel-images: app
	"$(APP)/Contents/MacOS/$(APP_NAME)" --showcase docs/en
	"$(APP)/Contents/MacOS/$(APP_NAME)" --showcase docs zh
	"$(APP)/Contents/MacOS/$(APP_NAME)" --showcase docs/en screen
	"$(APP)/Contents/MacOS/$(APP_NAME)" --showcase docs zh screen
	mv docs/en/panel.png docs/en/panel-glass.png && mv docs/en/candidates.png docs/en/candidates-glass.png
	mv docs/panel.png docs/panel-glass.png && mv docs/candidates.png docs/candidates-glass.png

# The website's panel pictures, public/images/panel-swipe.jpg and panel-swipe-zh.jpg in SITE_DIR (the checkout of
# MicroZ-LLC/AllInOneIME-site): drawn offscreen (no screen needed), the backdrop without text, scaled to 1520 × 900
# (Scripts/make-site-images.sh). Run on the Mac mini.
site-images: app
	@test -d "$(SITE_DIR)/public" || { echo "error: no $(SITE_DIR)/public; check out MicroZ-LLC/AllInOneIME-site there, or set SITE_DIR"; exit 1; }
	Scripts/make-site-images.sh "$(APP)/Contents/MacOS/$(APP_NAME)" "$(SITE_DIR)/public/images"

# Types into a real NSTextView in a separate app through the *installed* input method and the
# system text input path (switches the input source for the test and restores it afterwards).
# Needs an unlocked screen; the harness window comes to the front for about a minute.
REALTEST     := $(BUILD_DIR)/RealTest.app
REALTEST_BIN := $(REALTEST)/Contents/MacOS/RealTest
TEST_LOGS    := $(HOME)/Library/Logs/AllInOneIME
REALTEST_OUT ?= $(TEST_LOGS)/realtest
realtest: realtest-build realtest-run

realtest-build:
	rm -rf "$(REALTEST)"
	mkdir -p "$(REALTEST)/Contents/MacOS"
	cp Scripts/RealTest-Info.plist "$(REALTEST)/Contents/Info.plist"
	swiftc -O -o "$(REALTEST_BIN)" Scripts/realapp-test.swift -framework AppKit -framework Carbon
	codesign --force --sign - "$(REALTEST)"

# Runs the already built harness; the input source is restored here too in case the test hung. Only PASSED passes:
# INCOMPLETE, SKIPPED or BLOCKED (checks skipped for secure input: a password field, the lock screen) is reported as
# incomplete and exits 2, as the self-test's skips do; FAILED, or no result, exits 1.
realtest-run:
	rm -rf "$(REALTEST_OUT)"
	mkdir -p "$(REALTEST_OUT)"
	open -W -n --stdout "$(REALTEST_OUT)/output.txt" --stderr "$(REALTEST_OUT)/stderr.txt" "$(REALTEST)" --args "$(REALTEST_OUT)"
	@"$(REALTEST_BIN)" --restore-input-source "$(REALTEST_OUT)"
	@cat "$(REALTEST_OUT)/output.txt"
	@if grep -qE '^REALTEST PASSED' "$(REALTEST_OUT)/output.txt"; then exit 0; \
	elif grep -qE '^REALTEST (INCOMPLETE|SKIPPED|BLOCKED)' "$(REALTEST_OUT)/output.txt"; then \
		echo "realtest: incomplete (exit 2): no check failed, but some were skipped" >&2; exit 2; \
	else echo "realtest: failed (exit 1)" >&2; exit 1; fi

# Runs the real-app test automatically once the screen is unlocked (temporary launchd job, not
# persisted across logins; it removes itself when done). Log: ~/Library/Logs/AllInOneIME/realtest-watch.log
WATCH_LABEL := com.allinoneime.realtest-watch
WATCH_PLIST := $(TEST_LOGS)/realtest-watch.plist
realtest-when-unlocked: realtest-build
	@launchctl bootout gui/$$(id -u)/$(WATCH_LABEL) 2>/dev/null || true
	mkdir -p "$(TEST_LOGS)"
	rm -f "$(WATCH_PLIST)"
	plutil -create xml1 "$(WATCH_PLIST)"
	plutil -insert Label -string $(WATCH_LABEL) "$(WATCH_PLIST)"
	plutil -insert ProgramArguments -array "$(WATCH_PLIST)"
	plutil -insert ProgramArguments -string /bin/sh -append "$(WATCH_PLIST)"
	plutil -insert ProgramArguments -string "$(CURDIR)/Scripts/realtest-when-unlocked.sh" -append "$(WATCH_PLIST)"
	plutil -insert ProcessType -string Interactive "$(WATCH_PLIST)"
	launchctl bootstrap gui/$$(id -u) "$(WATCH_PLIST)"
	launchctl kickstart gui/$$(id -u)/$(WATCH_LABEL)
	@echo "Scheduled: the real-app test runs once after the next unlock (cancel: make realtest-cancel)"

realtest-cancel:
	@launchctl bootout gui/$$(id -u)/$(WATCH_LABEL) 2>/dev/null || true
	rm -f "$(WATCH_PLIST)"

cli:
	swift build -c $(CONFIG) --product allinoneime-cli
	Scripts/check-weak-links.sh "$$(swift build -c $(CONFIG) --show-bin-path)/allinoneime-cli"
	@echo "Run: $$(swift build -c $(CONFIG) --show-bin-path)/allinoneime-cli <sentence>"

clean:
	rm -rf .build "$(BUILD_DIR)"

# ThirdParty only when it is this checkout's own folder: never a shared one, a link to one or the one
# ALLINONEIME_THIRDPARTY names.
distclean: clean
	@if [ -d ThirdParty ] && [ ! -L ThirdParty ] && \
	   { [ -z "$(ALLINONEIME_THIRDPARTY)" ] || [ "$$(cd ThirdParty && pwd -P)" != "$$(cd "$(ALLINONEIME_THIRDPARTY)" 2>/dev/null && pwd -P)" ]; }; then \
		echo "rm -rf ThirdParty"; rm -rf ThirdParty; \
	elif [ -e ThirdParty ] || [ -n "$(ALLINONEIME_THIRDPARTY)" ]; then \
		echo "distclean: the shared ThirdParty is kept ($(or $(ALLINONEIME_THIRDPARTY),ThirdParty is a link))"; \
	fi

# A rule with FORCE as a prerequisite always runs its recipe, which decides itself whether its output is current.
FORCE:

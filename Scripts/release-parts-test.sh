#!/bin/sh
# `make release-parts`, Scripts/stage-dmg-files.sh and Scripts/check-release-parts.sh without a build: a scratch folder
# with this Makefile, Resources/ and the scripts, a ThirdParty of small files, and fake tools (swift writes a small file
# for a product and the interface text's tables, codesign writes a signature file, security says no certificate is
# there), which log how they were called. It refuses to run without PARTS_DIR, and in a folder that isn't empty,
# before it builds anything; what it leaves is exactly what the release pipeline takes; every `swift build` is universal
# and keeps to Package.resolved; every signature is ad hoc, and the profile goes in after it; and `make installer-app`
# still puts the two apps in the installer before it signs it. Offline. Run by `make lint` (release-parts-check).
#
#   Scripts/release-parts-test.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/.." && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/allinoneime-release-parts-test.XXXXXX")
trap 'rm -rf "$work"' EXIT
# The make that runs this (`make -k lint LINT_BASE=…`) isn't the one under test.
unset MAKEFLAGS MFLAGS MAKELEVEL ALLINONEIME_THIRDPARTY DIST_PROFILE DIST_ARCHS SIGN_IDENTITY PROFILE ARCHS PARTS_DIR \
    SWIFT_BUILD_FLAGS PROFILE_ALL_DEVICES CONFIG
failures=0
checks=0
ok() { checks=$((checks + 1)); echo "✔ $1"; }
bad() { checks=$((checks + 1)); failures=$((failures + 1)); echo "✘ $1"; [ -z "${2:-}" ] || sed 's/^/    /' "$2"; }

# The checkout: this Makefile and what its recipes copy.
app=$work/checkout
mkdir -p "$app/Scripts" "$work/bin" "$work/core/Resources"
cp "$repo/Makefile" "$repo/LICENSE" "$repo/THIRD_PARTY_NOTICES.md" "$repo/Package.resolved" "$app/"
cp -R "$repo/Resources" "$app/Resources"
cp "$here/stage-dmg-files.sh" "$here/check-release-parts.sh" "$here/sign-identity.sh" "$app/Scripts/"
echo '{}' >"$work/core/Resources/Localizable.xcstrings"
fake() { printf '#!/bin/sh\n%s\n' "$2" >"$1" && chmod +x "$1"; }
# What only reads or changes a real binary, or needs the core's checkout.
for script in check-weak-links strip-rpaths check-bundle-licenses; do fake "$app/Scripts/$script.sh" 'exit 0'; done
fake "$app/Scripts/split-symbols.sh" 'mkdir -p "$2/$(basename "$1").dSYM" && echo names >"$2/$(basename "$1").dSYM/names"'
fake "$app/Scripts/core-dir.sh" "echo '$work/core'"

# ThirdParty: every file the recipes take from it, and what a build of the app looks for, so that nothing is fetched. No
# Chinese pack: the app doesn't need it.
value() { sed -n "s/^$1 *:= *//p" "$app/Makefile"; }
third=$app/ThirdParty
put() { mkdir -p "$(dirname "$third/$1")" && echo "$1" >"$third/$1"; }
put librime/dist/lib/librime.1.dylib
for plugin in lua octagram predict; do put "librime/dist/lib/rime-plugins/librime-$plugin.dylib"; done
for name in $(sed -n '/^OPENCC_FILES/,/^$/p' "$app/Makefile" | grep -Eo '[A-Za-z0-9]+\.(json|ocd2)'); do put "opencc/$name"; done
mkdir "$app/SpeechHelper" && cp "$repo"/SpeechHelper/* "$app/SpeechHelper/" && touch -t 201901010000 "$app"/SpeechHelper/*
for lib in $(sed -n '/^LLAMA_LIBS/,/^$/p' "$app/Makefile" | grep -Eo 'lib[a-z-]+\.1\.dylib'); do put "llama-$(value LLAMA_VERSION)/lib/$lib"; done
put rime-aux-code/LICENSE
put rime-aux-code/lua/aux_code.lua
for name in $(value AUX_CODE_TABLES) $(value AUX_CODE_PACK_TABLE); do put "rime-aux-code/aux_code/$name"; done
put rime-aux-code/moqima-tables/LICENSE
put rime-aux-code/rime-wubi/LICENSE
put rime-aux-code/rime-wubi/AUTHORS
put rime-zhuyin/rime-bopomofo/LICENSE
put rime-zhuyin/rime-essay/AUTHORS
put rime-wubi/LICENSE
put rime-wubi/AUTHORS
# The icons are made of older files.
find "$app/Resources" -type f -exec touch -t 202001010000 {} +
find "$app/Scripts" -type f -exec touch -t 201901010000 {} +
touch -t 201901010000 "$app/Resources/AppIcon.png"
for name in make-icon make-app-icon; do echo "// not run" >"$app/Scripts/$name.swift" && touch -t 201901010000 "$app/Scripts/$name.swift"; done

# The tools.
log=$work/log
bin=$work/products
cat >"$work/bin/swift" <<EOF
#!/bin/sh
echo "swift \$*" >>"$log"
case "\$1 \$*" in
"build "*--show-bin-path*) echo "$bin" ;;
"build "*)
    while [ "\$1" != --product ]; do shift; done
    mkdir -p "$bin/AllInOneIME-Core_AllInOneIMECore.bundle/Contents/Resources"
    echo words >"$bin/AllInOneIME-Core_AllInOneIMECore.bundle/Contents/Resources/RedactionWords.txt"
    echo glyphs >"$bin/AllInOneIME-Core_AllInOneIMECore.bundle/Contents/Resources/NamedGlyphs.txt"
    echo glyphs >"$bin/AllInOneIME-Core_AllInOneIMECore.bundle/Contents/Resources/NamedGlyphsOwn.txt"
    echo "\$2" >"$bin/\$2" && chmod +x "$bin/\$2" ;;
"package "*--merge*)
    while [ "\$1" != --merge ]; do shift; done
    echo '{}' >"\$2" ;;
*) echo "the fake swift doesn't know: \$*" >&2; exit 1 ;;
esac
EOF
cat >"$work/bin/xcrun" <<EOF
#!/bin/sh
if [ "\$1" = clang++ ] || [ "\$1" = clang ]; then
    while [ "\$1" != -o ]; do shift; done
    echo helper >"\$2" && exit
fi
[ "\$1 \$2" = "xcstringstool compile" ] || { echo "the fake xcrun doesn't know: \$*" >&2; exit 1; }
mkdir -p "\$5/fr.lproj" && echo text >"\$5/fr.lproj/Localizable.strings"
EOF
cat >"$work/bin/codesign" <<EOF
#!/bin/sh
echo "codesign \$*" >>"$log"
[ "\$1" != --verify ] || exit 0
for last in "\$@"; do :; done
[ ! -d "\$last" ] || {
    [ ! -e "\$last/Contents/embedded.provisionprofile" ] || echo "signed with the profile in it" >>"$log"
    [ ! -e "\$last/Contents/Resources/Payload.zip" ] || echo "signed with Payload.zip in it" >>"$log"
    mkdir -p "\$last/Contents/_CodeSignature" && echo signature >"\$last/Contents/_CodeSignature/CodeResources"
}
EOF
fake "$work/bin/security" 'exit 1'
fake "$work/bin/curl" "echo \"curl \$*\" >>'$log'; exit 1"
chmod +x "$work/bin/"*
PATH=$work/bin:$PATH
export PATH

run() { : >"$log"; (cd "$app" && make "$@") >"$work/out" 2>&1; }  # make's arguments
# refused WHAT WHY [ARGUMENT…]: make release-parts fails, saying WHY, before any tool ran.
refused() {
    what=$1 why=$2
    shift 2
    if run release-parts "$@"; then bad "$what: it ran" "$work/out"
    elif ! grep -Fq -- "$why" "$work/out"; then bad "$what: failed for another reason" "$work/out"
    elif [ -s "$log" ]; then bad "$what: refused only after it built something" "$log"
    else ok "$what: refused"; fi
}

refused "no PARTS_DIR" "needs PARTS_DIR"
mkdir -p "$work/full" "$work/empty" && touch "$work/full/.hidden"
refused "a folder that isn't empty" "isn't an empty folder" PARTS_DIR="$work/full"
[ "$(ls -A "$work/full")" = .hidden ] && ok "what was there is left alone" || bad "what was there is left alone"
refused "a file" "isn't an empty folder" PARTS_DIR="$work/full/.hidden"
ln -s nowhere "$work/link"
refused "a link to nothing" "isn't an empty folder" PARTS_DIR="$work/link"
refused "no profile" "needs DIST_PROFILE" PARTS_DIR="$work/none" DIST_PROFILE=

for parts in "$work/empty" "$work/a new/folder"; do
    if run release-parts PARTS_DIR="$parts"; then ok "make release-parts into $(basename "$parts")"
    else bad "make release-parts into $(basename "$parts")" "$work/out"; continue; fi
    if "$app/Scripts/check-release-parts.sh" "$parts" >"$work/out" 2>&1; then ok "its files are the pipeline's"
    else bad "its files are the pipeline's" "$work/out"; fi
done
parts=$work/empty

if unzip -l "$app"/build/AllInOneIME-*-symbols.zip >"$work/out" 2>&1 &&
    [ "$(grep -c 'AllInOneIME.*\.dSYM/names$' "$work/out")" = 3 ]; then ok "the three apps' symbols are in build/, not in the parts"
else bad "the three apps' symbols are in build/, not in the parts" "$work/out"; fi
grep '^swift build' "$log" >"$work/builds" || true
grep -v -- '--disable-automatic-resolution --arch arm64 --arch x86_64' "$work/builds" >"$work/other" || true
if [ -s "$work/builds" ] && [ ! -s "$work/other" ]; then ok "every swift build is universal and keeps to Package.resolved"
else bad "every swift build is universal and keeps to Package.resolved" "$work/other"; fi
grep '^codesign --force' "$log" >"$work/signed" || true
grep -v '^codesign --force --sign - ' "$work/signed" >"$work/other" || true
if [ "$(wc -l <"$work/signed" | tr -d ' ')" = 4 ] && [ ! -s "$work/other" ]; then ok "every signature is ad hoc"
else bad "every signature is ad hoc (the libraries', the three apps')" "$log"; fi
if grep -q '^signed with\|^curl' "$log"; then bad "no profile or Payload.zip when signed, nothing fetched" "$log"
else ok "no profile or Payload.zip when signed, nothing fetched"; fi
if cmp -s "$parts/payload/AllInOneIME.app/Contents/embedded.provisionprofile" \
    "$app/Resources/Signing/AllInOneIME-DeveloperID.provisionprofile"; then ok "the profile is DIST_PROFILE's file"
else bad "the profile is DIST_PROFILE's file"; fi
if find "$app/build" -name '*.app' -o -name payload | grep -q .; then bad "no app is left in build/"
else ok "no app is left in build/"; fi

# stage-dmg-files.sh: each file from where it should be.
same() { if cmp -s "$parts/dmg-stage/$1" "$app/$2"; then ok "$1 is $2"; else bad "$1 is $2"; fi; }
same "Read Me 安装说明.txt" Resources/DMG-ReadMe.txt
same LICENSE.txt LICENSE
same LICENSE-GPL-3.0.txt Resources/licenses/GPL-3.0.txt
same LICENSE-Zhuyin-data-LGPL-3.0.txt ThirdParty/rime-zhuyin/rime-bopomofo/LICENSE
same LICENSE-Wubi-data-LGPL-3.0.txt ThirdParty/rime-wubi/LICENSE
same THIRD_PARTY_NOTICES.md THIRD_PARTY_NOTICES.md
same .VolumeIcon.icns Resources/AppIcon.icns
mkdir "$work/stage" && mv "$third" "$work/shared"
if ALLINONEIME_THIRDPARTY=$work/shared "$app/Scripts/stage-dmg-files.sh" "$work/stage" >"$work/out" 2>&1 &&
    [ "$(find "$work/stage" -type f | wc -l | tr -d ' ')" = 7 ]; then ok "a shared ThirdParty (ALLINONEIME_THIRDPARTY)"
else bad "a shared ThirdParty (ALLINONEIME_THIRDPARTY)" "$work/out"; fi
mkdir "$work/stage2"
if "$app/Scripts/stage-dmg-files.sh" "$work/stage2" >"$work/out" 2>&1; then bad "a license that isn't there: it passed"
else ok "a license that isn't there: it fails"; fi
mv "$work/shared" "$third"

# check-release-parts.sh says no to anything else.
wrong() {  # WHAT WHY: the parts as they are now fail, naming WHY
    if "$app/Scripts/check-release-parts.sh" "$parts" >"$work/out" 2>&1; then bad "the check passes $1"
    elif grep -Fq -- "$2" "$work/out"; then ok "the check fails $1"
    else bad "the check fails $1 for another reason" "$work/out"; fi
}
installer="$parts/installer/Install AllInOneIME.app/Contents"
touch "$installer/Resources/Payload.zip" && wrong "an installer with Payload.zip" Payload.zip
rm "$installer/Resources/Payload.zip"
touch "$parts/dmg-stage/extra.txt" && wrong "a file more on the disk image" "> dmg-stage/extra.txt"
rm "$parts/dmg-stage/extra.txt" "$parts/dmg-stage/LICENSE.txt" && wrong "a license missing" "< dmg-stage/LICENSE.txt"
cp "$app/LICENSE" "$parts/dmg-stage/LICENSE.txt"
rm "$parts/payload/AllInOneIME.app/Contents/embedded.provisionprofile" && wrong "no profile" embedded.provisionprofile

# make installer-app (what `make dmg` runs) shares the installer's steps: the apps go in, then it is signed.
if run installer-app SIGN_IDENTITY= PROFILE= && grep -q '^signed with Payload.zip in it' "$log" &&
    unzip -l "$app/build/Install AllInOneIME.app/Contents/Resources/Payload.zip" >"$work/out" &&
    grep -q 'AllInOneIME.app/Contents/MacOS/AllInOneIME$' "$work/out" &&
    grep -q 'AllInOneIME Settings.app/Contents/MacOS/AllInOneIMESettings$' "$work/out" &&
    ! grep -q -- --disable-automatic-resolution "$log"; then ok "make installer-app: both apps in Payload.zip, then signed"
else bad "make installer-app: both apps in Payload.zip, then signed" "$work/out"; fi

if [ "$failures" -gt 0 ]; then
    echo "release-parts-test: $failures of $checks failed" >&2
    exit 1
fi
echo "release-parts-test: all $checks passed"

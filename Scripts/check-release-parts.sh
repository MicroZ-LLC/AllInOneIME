#!/bin/sh
# What `make release-parts` left in PARTS_DIR, by name: exactly the three apps and the disk image's seven other files,
# each app with its executable, the input method with its provisioning profile, and the installer without Payload.zip.
# The release pipeline (MicroZ-LLC/AllInOneIME-release) checks far more before it signs them (every binary and its
# architectures, the Info.plists, links, modes); this fails early, in quality.yml's release-parts and in
# Scripts/release-parts-test.sh.
# Usage: Scripts/check-release-parts.sh PARTS_DIR
set -eu
parts=${1:?usage: check-release-parts.sh PARTS_DIR}
[ -d "$parts" ] || { echo "check-release-parts: no folder $parts" >&2; exit 1; }
work=$(mktemp -d "${TMPDIR:-/tmp}/allinoneime-parts-check.XXXXXX")
trap 'rm -rf "$work"' EXIT
export LC_ALL=C

sort >"$work/expected" <<'EOF'
dmg-stage
dmg-stage/.VolumeIcon.icns
dmg-stage/LICENSE-GPL-3.0.txt
dmg-stage/LICENSE-Wubi-data-LGPL-3.0.txt
dmg-stage/LICENSE-Zhuyin-data-LGPL-3.0.txt
dmg-stage/LICENSE.txt
dmg-stage/Read Me 安装说明.txt
dmg-stage/THIRD_PARTY_NOTICES.md
installer
installer/Install AllInOneIME.app
payload
payload/AllInOneIME Settings.app
payload/AllInOneIME.app
EOF
(cd "$parts" && find . -mindepth 1 -maxdepth 2) | sed 's|^\./||' | sort >"$work/found"
status=0
diff "$work/expected" "$work/found" >"$work/diff" || {
    echo "check-release-parts: $parts holds something else than it should (< missing, > not expected):" >&2
    sed -n '/^[<>]/p' "$work/diff" >&2
    status=1
}
for file in "payload/AllInOneIME.app/Contents/MacOS/AllInOneIME" \
    "payload/AllInOneIME.app/Contents/embedded.provisionprofile" \
    "payload/AllInOneIME Settings.app/Contents/MacOS/AllInOneIMESettings" \
    "installer/Install AllInOneIME.app/Contents/MacOS/AllInOneIMEInstaller" \
    "dmg-stage/.VolumeIcon.icns" "dmg-stage/LICENSE-GPL-3.0.txt" "dmg-stage/LICENSE-Wubi-data-LGPL-3.0.txt" \
    "dmg-stage/LICENSE-Zhuyin-data-LGPL-3.0.txt" "dmg-stage/LICENSE.txt" "dmg-stage/Read Me 安装说明.txt" \
    "dmg-stage/THIRD_PARTY_NOTICES.md"; do
    if [ ! -f "$parts/$file" ] || [ -L "$parts/$file" ] || [ ! -s "$parts/$file" ]; then
        echo "check-release-parts: $file is missing, empty or not a file" >&2
        status=1
    fi
done
payload="installer/Install AllInOneIME.app/Contents/Resources/Payload.zip"
if [ -e "$parts/$payload" ] || [ -L "$parts/$payload" ]; then
    echo "check-release-parts: $payload is there: the pipeline makes it, of the signed apps" >&2
    status=1
fi
[ "$status" = 0 ] || exit 1
echo "check-release-parts: $parts holds the three apps and the disk image's seven files, nothing else"

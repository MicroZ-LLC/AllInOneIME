#!/bin/sh
# The files beside the installer on the release disk image, copied into STAGE (a folder that is there): the read-me,
# the licenses, the notices and the volume's icon. One list for both ways a disk image is made: Scripts/make-dmg.sh
# (`make dmg`) and `make release-parts`, whose dmg-stage the release pipeline (MicroZ-LLC/AllInOneIME-release) puts on
# its image; its pins.json (dmg.stage_files) names the same seven and refuses any other.
# Usage: Scripts/stage-dmg-files.sh STAGE
set -eu

stage=${1:?usage: stage-dmg-files.sh STAGE}
[ -d "$stage" ] || { echo "stage-dmg-files: no folder $stage" >&2; exit 1; }
repo=$(cd "$(dirname "$0")/.." && pwd)
# Where `make deps` put the license of the Wubi 86 shape codes' table (LGPL-3.0; the image has it under the two names
# the pipeline knows): $ALLINONEIME_THIRDPARTY if it is set, else the
# repository's ThirdParty (Makefile).
thirdparty=${ALLINONEIME_THIRDPARTY:-$repo/ThirdParty}

cp "$repo/Resources/DMG-ReadMe.txt" "$stage/Read Me 安装说明.txt"
cp "$repo/LICENSE" "$stage/LICENSE.txt"
# The GPL-3.0's text, which the LGPL-3.0 of the Wubi 86 shape codes' table asks to go with it (the app has the same copy:
# Contents/Resources/licenses). Nothing GPL is on the image: rime-ice's files are the Chinese language pack's.
cp "$repo/Resources/licenses/GPL-3.0.txt" "$stage/LICENSE-GPL-3.0.txt"
cp "$thirdparty/rime-aux-code/rime-wubi/LICENSE" "$stage/LICENSE-Zhuyin-data-LGPL-3.0.txt"
cp "$thirdparty/rime-aux-code/rime-wubi/LICENSE" "$stage/LICENSE-Wubi-data-LGPL-3.0.txt"
cp "$repo/THIRD_PARTY_NOTICES.md" "$stage/THIRD_PARTY_NOTICES.md"
cp "$repo/Resources/AppIcon.icns" "$stage/.VolumeIcon.icns"

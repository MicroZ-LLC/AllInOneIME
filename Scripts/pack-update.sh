#!/bin/sh
# The update for one kind of chip, much smaller than the universal zip (docs/releasing.md). Two steps, since the apps
# have to be signed between them (thinning breaks their signatures):
#   Scripts/pack-update.sh thin FOLDER ARCH    keeps only ARCH (arm64 or x86_64) in the two apps in FOLDER
#   Scripts/pack-update.sh pack FOLDER ARCHIVE makes the .tar.xz of the two signed apps
set -eu
usage() { echo "usage: pack-update.sh thin FOLDER arm64|x86_64 | pack FOLDER ARCHIVE.tar.xz" >&2; exit 2; }
[ $# -eq 3 ] || usage
folder=$2
for app in "AllInOneIME.app" "AllInOneIME Settings.app"; do
    [ -d "$folder/$app" ] || { echo "error: no $app in $folder" >&2; exit 1; }
done

case "$1" in
thin)
    arch=$3
    case "$arch" in arm64 | x86_64) ;; *) usage ;; esac
    list=$(mktemp "${TMPDIR:-/tmp}/allinoneime-thin.XXXXXX")
    trap 'rm -f "$list"' EXIT
    find "$folder/AllInOneIME.app/Contents" "$folder/AllInOneIME Settings.app/Contents" -type f \
        \( -path '*/MacOS/*' -o -name '*.dylib' \) > "$list"
    while IFS= read -r file; do
        archs=$(lipo -archs "$file")
        case " $archs " in
        " $arch ") ;;
        *" $arch "*) lipo "$file" -thin "$arch" -output "$file.thin" && cat "$file.thin" > "$file" && rm "$file.thin" ;;
        *) echo "error: $file has no $arch ($archs)" >&2; exit 1 ;;
        esac
    done < "$list"
    ;;
pack)
    for app in "AllInOneIME.app" "AllInOneIME Settings.app"; do codesign --verify --strict --deep "$folder/$app"; done
    COPYFILE_DISABLE=1 tar --no-xattrs --no-acls --no-fflags --options xz:compression-level=9 \
        -cJf "$3" -C "$folder" "AllInOneIME.app" "AllInOneIME Settings.app"
    ;;
*) usage ;;
esac

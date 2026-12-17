#!/bin/bash
# The website's panel pictures (public/images/panel-swipe.jpg, panel-swipe-zh.jpg in MicroZ-LLC/AllInOneIME-site, the
# website's repository, checked out beside this one unless OUT-DIR says otherwise): the menu bar panel drawn
# offscreen by `--showcase … site` (the colorful backdrop without its slide's text, 1520:900 around the panel), scaled
# to 1520 × 900 and written as JPEG. Usage: Scripts/make-site-images.sh APP-BINARY [OUT-DIR (default ../AllInOneIME-site/public/images)]
set -euo pipefail
bin=${1:?usage: make-site-images.sh APP-BINARY [OUT-DIR]}
root=$(cd "$(dirname "$0")/.." && pwd)
out=${2:-$root/../AllInOneIME-site/public/images}
mkdir -p "$out"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for lang in en zh; do
    suffix=""; args=(); [ "$lang" = zh ] && { suffix="-zh"; args=(zh); }
    # Sample data only; a private home so nothing of the user's is read.
    HOME="$tmp/home" CFFIXED_USER_HOME="$tmp/home" "$bin" --showcase "$tmp/$lang" site ${args[@]+"${args[@]}"} >"$tmp/$lang.log" 2>&1 || true
    [ -s "$tmp/$lang/panel-swipe.png" ] || { echo "no panel-swipe.png for $lang:" >&2; cat "$tmp/$lang.log" >&2; exit 1; }
    sips -z 900 1520 -s format jpeg -s formatOptions 85 "$tmp/$lang/panel-swipe.png" --out "$out/panel-swipe$suffix.jpg" >/dev/null
    echo "$out/panel-swipe$suffix.jpg"
done

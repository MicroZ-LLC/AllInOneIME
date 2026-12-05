#!/bin/bash
# The website's panel pictures (site/public/images/panel-swipe.jpg, panel-swipe-zh.jpg): the menu bar panel drawn
# offscreen by `--showcase … site` (the colorful backdrop without its slide's text, 1520:900 around the panel), scaled
# to 1520 × 900 and written as JPEG. Usage: Scripts/make-site-images.sh APP-BINARY [OUT-DIR (default site/public/images)]
set -euo pipefail
bin=${1:?usage: make-site-images.sh APP-BINARY [OUT-DIR]}
root=$(cd "$(dirname "$0")/.." && pwd)
out=${2:-$root/site/public/images}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for lang in en zh; do
    suffix=""; args=(); [ "$lang" = zh ] && { suffix="-zh"; args=(zh); }
    # Sample data only; a private home so nothing of the user's is read.
    CFFIXED_USER_HOME="$tmp/home" "$bin" --showcase "$tmp/$lang" site ${args[@]+"${args[@]}"} >/dev/null
    sips -z 900 1520 -s format jpeg -s formatOptions 85 "$tmp/$lang/panel-swipe.png" --out "$out/panel-swipe$suffix.jpg" >/dev/null
    echo "$out/panel-swipe$suffix.jpg"
done

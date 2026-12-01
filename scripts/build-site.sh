#!/usr/bin/env bash
# Builds the GitHub Pages site:
#   /        product design spec (meta/design/product-design.html, wrapped into a full HTML document)
#   /demo/   the v1 web app in demo mode (sample data, separate database; see web/demo.js)
# Usage: scripts/build-site.sh [out_dir] [version]   – defaults: _site, dev
# Also works offline: open <out_dir>/index.html, or serve <out_dir> to try the demo.
set -euo pipefail
cd "$(dirname "$0")/.."
out=${1:-_site}
version=${2:-dev}
rm -rf "$out"
mkdir -p "$out/demo"
{
  printf '<!doctype html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n'
  printf '<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">\n</head>\n<body>\n'
  cat meta/design/product-design.html
  printf '\n</body>\n</html>\n'
} > "$out/index.html"
cp -R meta/design/screens "$out/screens"
cp -R web/. "$out/demo/"
sed -i.bak "s/^const VERSION = .*/const VERSION = '$version';/" "$out/demo/sw.js" && rm "$out/demo/sw.js.bak"
echo "Site built in $out (version $version)"

#!/usr/bin/env bash
# Builds the GitHub Pages site:
#   /        live demo: a phone running the app with sample data, plus a list to jump to any screen
#            (meta/design/showcase.html)
#   /demo/   the web app in demo mode it embeds (separate database; see web/demo.js)
# Usage: scripts/build-site.sh [out_dir] [version]   – defaults: _site, dev
# Serve <out_dir> to try it (the page drives the embedded app, so it needs http, not file://).
set -euo pipefail
cd "$(dirname "$0")/.."
out=${1:-_site}
version=${2:-dev}
rm -rf "$out"
mkdir -p "$out/demo"
cp meta/design/showcase.html "$out/index.html"
cp meta/design/social-preview.png "$out/social-preview.png"
# Kill switch for browsers that still run the old PWA service worker registered at the site root
# (before the app moved to /demo/): it clears the root app's caches, unregisters itself and reloads
# open pages so they get the current site.
cat > "$out/sw.js" <<'JS'
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', event => event.waitUntil((async () => {
  const keys = await caches.keys();
  await Promise.all(keys.filter(k => k.startsWith('pf-')).map(k => caches.delete(k)));
  await self.registration.unregister();
  const windows = await self.clients.matchAll({type: 'window'});
  windows.forEach(w => w.navigate(w.url));
})()));
JS
cp -R web/. "$out/demo/"
sed -i.bak "s/^const VERSION = .*/const VERSION = '$version';/" "$out/demo/sw.js" && rm "$out/demo/sw.js.bak"
echo "Site built in $out (version $version)"

/* Service worker: stores the whole app on the device so it runs offline.
 *
 * "Cache-first" strategy: every launch is served from on-device storage and NOTHING is
 * re-downloaded. The browser only checks this (tiny) sw.js file to see if there's a new version.
 * When VERSION changes → the new version is downloaded once and used from the next launch.
 *
 * VERSION is stamped with the commit hash automatically when deploying via GitHub Actions / Netlify.
 * For manual deploys (drag & drop), run: ./scripts/bump-version.sh
 */
const VERSION = 'dev-1';
const CACHE = 'pf-' + VERSION;
const ASSETS = ['./', './index.html', './style.css', './app.js', './i18n.js', './bank-parser.js', './quick-parser.js', './demo.js', './groups.js', './plans.js', './vendor/capacitor.js', './vendor/chart.umd.js',
  './manifest.webmanifest', './icons/icon-192.png', './icons/icon-512.png',
  './vendor/fonts/plus-jakarta-sans.woff2', './vendor/fonts/plus-jakarta-sans-vietnamese.woff2'];

self.addEventListener('install', e => {
  // cache: 'reload' → bypass the HTTP cache so we always get the latest files from the server
  e.waitUntil(caches.open(CACHE)
    .then(c => c.addAll(ASSETS.map(u => new Request(u, {cache: 'reload'}))))
    .then(() => self.skipWaiting()));
});

self.addEventListener('activate', e => {
  e.waitUntil(caches.keys()
    .then(keys => Promise.all(keys.filter(k => k.startsWith('pf-') && k !== CACHE).map(k => caches.delete(k))))
    .then(() => self.clients.claim()));
});

self.addEventListener('fetch', e => {
  const req = e.request;
  const url = new URL(req.url);
  if (req.method !== 'GET' || url.origin !== location.origin) return; // sync API calls go straight to the network
  const key = req.mode === 'navigate' ? './index.html' : req;
  e.respondWith(caches.open(CACHE).then(async cache => {
    const cached = await cache.match(key, {ignoreSearch: true});
    if (cached) return cached;
    try {
      const res = await fetch(req);
      if (res && res.ok) cache.put(key, res.clone());
      return res;
    } catch (err) {
      return new Response('Offline', {status: 503, headers: {'Content-Type': 'text/plain; charset=utf-8'}});
    }
  }));
});

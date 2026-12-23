// TapDeck's service worker. tool/build_web.sh puts it in place of Flutter's,
// under the same file name so that installed apps find it.
//
// Flutter's own worker serves saved app code first, and a new version can stay
// stuck behind it. This one asks the network first, so opening the app online
// always runs the newest version. The saved copy is for when there is no
// connection, or a very slow one.
'use strict';

const CACHE = 'tapdeck';
const SLOW_MS = 4000;

self.addEventListener('install', (event) => {
  self.skipWaiting();
  event.waitUntil(caches.open(CACHE).then((cache) => cache.addAll(
    ['./', 'flutter_bootstrap.js', 'main.dart.js']
      .map((url) => new Request(url, { cache: 'no-cache' })))));
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const old = (await caches.keys()).filter((key) => key.startsWith('flutter-'));
    await Promise.all(old.map((key) => caches.delete(key)));
    await self.clients.claim();
    if (!old.length) return;
    // Pages opened under Flutter's worker are running its saved, older code.
    for (const client of await self.clients.matchAll()) {
      client.postMessage('tapdeck-updated');
    }
  })());
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET' || !request.url.startsWith(self.registration.scope)) return;
  if (request.url.includes('version.json')) return; // the update check
  event.respondWith(newest(event));
});

async function newest(event) {
  const url = event.request.url;
  const cache = await caches.open(CACHE);
  // One saved copy per file, whichever version its address asks for.
  const key = url.split('?')[0];
  const saved = await cache.match(key);
  // no-cache: let the server confirm that the browser's own copy is current.
  const network = fetch(url, { cache: 'no-cache' }).then((response) => {
    if (response.status >= 500) throw new Error('server error');
    if (response.ok) cache.put(key, response.clone()).catch(() => {});
    return response;
  });
  if (!saved) return network;
  const slow = new Promise((resolve) => setTimeout(resolve, SLOW_MS, saved));
  return Promise.race([network.catch(() => saved), slow]);
}

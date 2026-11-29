/* HIGHER 볼링클럽 통합 웹앱 · Service Worker
 * - 앱 껍데기(HTML·로고·매니페스트)만 캐시해서 홈 화면 앱이 빠르게 뜨게 한다.
 * - Supabase / Apps Script API 요청은 절대 캐시하지 않는다(항상 실시간).
 */
const VERSION = "higher-v1-2026-11-29";
const SHELL = [
  "./",
  "./index.html",
  "./manifest.json",
  "./logo.png",
  "./logo-mark.png",
  "./icon-192.png",
  "./icon-512.png",
  "./apple-touch-icon.png"
];

self.addEventListener("install", event => {
  event.waitUntil(
    caches.open(VERSION).then(cache => cache.addAll(SHELL).catch(() => {})).then(() => self.skipWaiting())
  );
});

self.addEventListener("activate", event => {
  event.waitUntil(
    caches.keys()
      .then(keys => Promise.all(keys.filter(k => k !== VERSION).map(k => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener("fetch", event => {
  const req = event.request;
  if (req.method !== "GET") return;

  const url = new URL(req.url);
  const sameOrigin = url.origin === self.location.origin;
  const isApi = /script\.google\.com|supabase\.co|googleusercontent\.com/.test(url.hostname);

  if (isApi) return; // API는 서비스 워커가 관여하지 않는다

  if (sameOrigin && req.mode === "navigate") {
    // 문서: 네트워크 우선, 실패하면 캐시된 index.html
    event.respondWith(
      fetch(req)
        .then(res => {
          const copy = res.clone();
          caches.open(VERSION).then(c => c.put("./index.html", copy)).catch(() => {});
          return res;
        })
        .catch(() => caches.match("./index.html").then(r => r || caches.match("./")))
    );
    return;
  }

  if (sameOrigin) {
    // 정적 파일: 캐시 우선
    event.respondWith(
      caches.match(req).then(hit => hit || fetch(req).then(res => {
        const copy = res.clone();
        caches.open(VERSION).then(c => c.put(req, copy)).catch(() => {});
        return res;
      }).catch(() => hit))
    );
  }
});

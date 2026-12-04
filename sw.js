/* HIGHER 볼링클럽 통합 웹앱 · Service Worker
 * - 앱 껍데기(HTML·로고·매니페스트)만 캐시해서 홈 화면 앱이 빠르게 뜨게 한다.
 * - 화면은 항상 네트워크 우선(새 수정이 즉시 반영), 실패했을 때만 캐시를 쓴다.
 * - Supabase / Apps Script API 요청은 절대 캐시하지 않는다(항상 실시간).
 * - HighRoll @태그 웹 푸시(잠금화면 알림)를 받아 표시한다.
 */
const VERSION = "higher-v42.10-2026-12-05";
const SHELL = [
  "./",
  "./index.html",
  "./manifest.json",
  "./logo.png",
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
  if (!sameOrigin) return;

  // 문서·정적 파일 모두 네트워크 우선 → 성공하면 캐시 갱신, 실패하면 캐시로 대체
  const isDoc = req.mode === "navigate";
  const cacheKey = isDoc ? "./index.html" : req;
  // 문서는 HTTP 캐시도 건너뛰어 항상 최신 HTML을 받고, 이미지·아이콘은 기본 캐시 규칙을 따른다
  const netReq = isDoc ? fetch(req, { cache: "no-store" }) : fetch(req);
  event.respondWith(
    netReq
      .then(res => {
        if (res && res.ok) {
          const copy = res.clone();
          caches.open(VERSION).then(c => c.put(cacheKey, copy)).catch(() => {});
        }
        return res;
      })
      .catch(() => caches.match(cacheKey).then(r => r || caches.match("./index.html")).then(r => r || caches.match("./")))
  );
});

/* ────────── 웹 푸시: 잠금화면/알림센터 표시 ────────── */
/* 홈 화면 아이콘 배지 — 푸시가 왔을 때 앱을 열지 않아도 아이콘에 숫자가 뜬다.
   페이로드에 정확한 미읽음 수(unread)가 있으면 그 값, 없으면 지금 배지 + 1.
   Badging API(registration.setAppBadge)를 지원하지 않는 브라우저(iOS 일부)에서는
   조용히 넘어가고, 앱을 열면 index.html 이 서버의 정확한 수로 다시 맞춘다. */
async function paintAppBadge(payload, data) {
  try {
    const reg = self.registration;
    const regSet = reg && typeof reg.setAppBadge === "function" ? reg.setAppBadge.bind(reg) : null;
    const navSet = self.navigator && typeof self.navigator.setAppBadge === "function"
      ? self.navigator.setAppBadge.bind(self.navigator) : null;
    const setFn = regSet || navSet;
    if (!setFn) return;
    const raw = payload.unread ?? data.unread ?? payload.badgeCount ?? data.badgeCount;
    const given = Number(raw);
    let v = Number.isFinite(given) && given > 0 ? Math.round(given) : 0;
    if (!v) {
      let cur = 0;
      try {
        if (reg && typeof reg.getAppBadge === "function") cur = Number(await reg.getAppBadge()) || 0;
        else if (self.navigator && typeof self.navigator.getAppBadge === "function") cur = Number(await self.navigator.getAppBadge()) || 0;
      } catch (e) {}
      v = cur + 1;
    }
    await setFn(v);
  } catch (e) {}
}

self.addEventListener("push", event => {
  let d = {};
  try { d = event.data ? event.data.json() : {}; } catch (e) {}
  const data = d.data || {};
  let url = d.url || (data.type === "new_suggestion" ? "./?tab=admin" : data.type === "meeting_invite" || data.type === "poll_created" || data.type === "meeting_remind" ? "./#meetings" : "./#highroll");
  // HighRoll 알림은 해당 글로 바로 이동할 수 있게 글 id를 쿼리로 붙인다 (?hrpost=<id>#highroll)
  if (data.post_id) {
    const q = (url.indexOf("?") >= 0 ? "&" : "?") + "hrpost=" + encodeURIComponent(data.post_id);
    url = url.indexOf("#") >= 0 ? url.replace("#", q + "#") : url + q;
  }
  event.waitUntil(Promise.all([
    self.registration.showNotification(d.title || "HIGHER", {
      body: d.body || "",
      icon: d.icon || "./icon-192.png",
      badge: d.badge || "./icon-192.png",
      tag: d.tag || "higher",
      data: Object.assign({}, data, { url: url }),
      renotify: true
    }),
    paintAppBadge(d, data)
  ]));
});

self.addEventListener("notificationclick", event => {
  event.notification.close();
  const url = (event.notification.data && event.notification.data.url) || "./#highroll";
  event.waitUntil(
    self.clients.matchAll({ type: "window", includeUncontrolled: true }).then(list => {
      for (const c of list) {
        if ("focus" in c) {
          try { c.navigate(url); } catch (e) {}
          return c.focus();
        }
      }
      return self.clients.openWindow(url);
    })
  );
});

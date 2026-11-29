# Cloudflare Pages 배포 정보

2026-11-29 배포 (Direct Upload, 무료 플랜).

| 항목 | 값 |
| --- | --- |
| Cloudflare 계정 | ckstn1234@gmail.com (account id `cc950e218fd9f56b4a3563969bddcad5`) |
| 프로젝트 | `higher-club` |
| 운영 주소 | https://higher-club.pages.dev |
| 현재 배포 | v18 (Production, 2026-11-29 16:11 KST, 활성 배포 `https://72bb76ad.higher-club.pages.dev`) |
| 배포 확인용 주소 | https://72bb76ad.higher-club.pages.dev (v17은 `482b6697`) |
| 캐시 버전 | `higher-v18-2026-11-29` |
| 업로드한 파일 | index.html, sw.js, manifest.json, logo.png, logo-mark.png, icon-192.png, icon-512.png, apple-touch-icon.png, README.md (9개) |
| 소스 | `work/higher-suggestion-box-live/` 커밋 `35672d5`, `work/higher-pages.zip` |
| 검증 | 배포본 `/` 응답 sha256 `8ebcddda…` = 로컬 `index.html`, `sw.js` sha256 `61048d5b…`, `README.md` `22862321…`, `VERSION` `higher-v18-2026-11-29` |

## v18·v17에 들어간 변경 (2026-11-29 16:06 v17 → 16:11 v18) — "로그인이 자꾸 풀리는" 문제

1. **토큰 갱신 single-flight** — 모듈 전역 `let refreshPromise = null;`을 두고 `refreshSession()`이 실행 중이면 새로 시작하지 않고 그 약속을 함께 기다린다(`finally`에서 해제). 1시간 이상 지난 뒤 앱을 열면 탭 복귀(`visibilitychange`)·알림 배지(`hrRefreshUnread`)·데이터 조회(`rpc`/`api`)가 동시에 갱신을 요청해, Supabase의 refresh token 재사용 감지로 두 번째 요청이 거절되며 세션이 통째로 날아가던 원인을 없앴다. 다른 탭이 이미 새 토큰을 받아 두었으면 그 토큰을 그대로 쓴다.
2. **일시 오류로 로그아웃하지 않음** — `refreshSession()`이 Auth 서버의 HTTP **400/401/403(토큰 무효·만료)일 때만** `err.invalidToken = true`를 달고, 네트워크 단절(`TypeError`)·5xx·429에서는 세션을 유지한다. `ensureFresh()`·`api()`는 `invalidToken`일 때만 `clearSession()`을 호출한다(지하철·엘리베이터에서 잠깐 끊겨도 로그인 유지, 다음 시도에서 자동 복구).
3. **rpc/sbFetch 안전 처리** — `await ensureFresh()` 뒤 `S.session`이 비었으면 `TypeError` 대신 `UNAUTHORIZED`("로그인이 만료되었습니다") 안내 오류를 던진다. `rpc()`는 응답이 401이면 한 번만 갱신해 재시도한다.
4. **선제 갱신** — 앱으로 돌아올 때(`visibilitychange` → visible) `ensureFresh()`를 먼저 조용히 실행하고, 15분마다 `setInterval`로 점검한다. 앱 시작 중 통신 실패로 세션이 남아 있으면 로그인 화면으로 내보내지 않고 6초 뒤 한 번 더 확인한다.
5. **`sw.js` v18** — `VERSION`을 `higher-v18-2026-11-29`로 올림(그 외 동작 동일).

> v17로 처음 올린 직후, 갱신 함수 안에서 잠금을 `finally`로 풀던 방식이 `NO_SESSION`(refresh token 없음)으로 **동기적으로 실패할 때 잠금이 남는** 문제를 발견해 v18에서 `p.then(release, release)` 방식으로 고쳤다. v17은 같은 날 16:11 v18 배포로 대체됐다.

## 확인한 것 (라이브, 2026-11-29)

- 운영 `https://higher-club.pages.dev/` 응답이 로컬 `index.html`과 **같은 바이트**(v18: sha256 `8ebcddda…`, `sw.js` `61048d5b…`, `README.md` `22862321…`). `Cache-Control: public, max-age=0, must-revalidate`라 기기 서비스 워커가 다음 실행 때 새 버전을 받는다.
- **임시 테스트 계정**(`qa_refresh_bot@higher.club`, 일반 회원)으로 실제 앱에서 v17·v18을 각각 검증하고 계정·세션·프로필을 모두 삭제했다(운영진 `admin` 계정은 로그인하지 않았다). 검증은 미리보기 배포(`authfix.higher-club.pages.dev` → v17, `authfix2.higher-club.pages.dev` → v18, 둘 다 운영과 같은 바이트)에서 했다.
  - 만료 시뮬레이션(`S.session.expires_at = now-1s`) 후 `Promise.all([ensureFresh(), ensureFresh(), ensureFresh()])` → `auth/v1/token` 요청 **1회**, 세션 유지, 새 토큰 발급.
  - 실제 진입점 3개 동시 호출(`rpc('my_profile')` + `rpc('highroll_unread_count')` + `ensureFresh()`) → 토큰 요청 **1회**, 두 RPC 모두 정상 응답.
  - 만료된 세션을 저장한 뒤 **새로고침**(= 앱 다시 열기) → 자동 갱신 후 로그인 유지(회원 명단 화면, 19명).
  - 토큰 요청을 `TypeError`(네트워크 단절)로 실패시킴 → `ensureFresh()` true, 세션·프로필 유지. 5xx(503) 응답 → 역시 세션 유지. 이후 정상 복구 시 갱신 성공.
  - refresh token이 **없는** 세션(`NO_SESSION`) → 잠금이 풀려(`refreshPromise === null`) 다음 갱신이 정상 동작(v18에서 고친 부분).
  - 무효한 refresh token(400) → 그때만 세션 정리, `rpc()`는 `TypeError` 없이 안내 오류.
  - 앱 복귀(`visibilitychange`) 경로: 이 자동화 브라우저는 탭을 바꿔도 `visibilitychange`가 발생하지 않아 이벤트 자체는 실측하지 못했고, 그 핸들러가 실행하는 경로(`ensureFresh()` → `hrRefreshUnread()`)는 위 동시 호출 테스트로 확인했다.
- 테스트용 미리보기 배포는 검증 후 모두 삭제(지금 `authfix`·`authfix2.higher-club.pages.dev` → 404).

## v16에 들어간 변경 (2026-11-29 15:03)

1. **새 익명 건의 → 운영진 폰 푸시 연결** — `submitSuggestion()`이 `submit_suggestion` RPC 응답의 건의 id로 `POST /functions/v1/send-highroll-push`(`{ kind: "new_suggestion", suggestion_id }`)를 anon 키로 호출한다(실패해도 접수는 성공 처리). 서버는 `suggestion_id`가 3분 이내 실제 건인지 확인하고 `suggestion_push_log`로 한 번만 발송한다.
2. **운영진 알림 딥링크** — 서비스 워커가 연 `?tab=admin`(또는 `#admin`)으로 들어오면, 운영진 로그인 상태에서 곧바로 `건의함 관리` 탭으로 이동한다(회원 뷰 중이었어도 운영진 뷰로 복귀). 비로그인은 로그인 화면으로 안내.
3. **`sw.js` v16** — `new_suggestion` 타입 푸시에 `d.url`이 없으면 `./?tab=admin`으로 여는 기본값 추가(기존 `?hrpost=` 로직 그대로).
4. **문구** — `건의함 관리` 안내를 “새 건의는 운영진 폰 알림(🔔에서 켜기)과 텔레그램으로도 갑니다.”로 수정.

## 앞으로 고칠 때 (수동 업로드)

1. `work/higher-suggestion-box-live/`의 파일을 고치고 `sw.js`의 `VERSION`을 올린다.
2. 사이트 루트 기준으로 zip을 만든다 (`index.html`이 zip 루트에 오도록).
3. Cloudflare 대시보드 → Workers & Pages → `higher-club` → Create deployment → zip 업로드 → **Production**이면 Save and deploy.
   - 운영에 올리기 전에 확인하고 싶으면 **Preview**를 고르고 Preview name(예: `authfix`)을 적으면 `<name>.higher-club.pages.dev`로 먼저 배포된다. 확인 후 그 배포의 `More actions → Delete deployment`로 지우면 alias도 함께 사라진다(2026-11-29 v17 검증에 사용).

GitHub Pages(`ckstn1234-hash.github.io/higher-suggestion-box/`)와는 별개 사이트이므로, 홈 화면에 추가한 앱도 기기에서 서로 다른 앱으로 잡힌다(저장 데이터·세션·캐시 공유 안 됨).

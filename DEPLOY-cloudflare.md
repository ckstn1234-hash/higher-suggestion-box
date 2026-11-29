# Cloudflare Pages 배포 정보

2026-11-29 배포 (Direct Upload, 무료 플랜).

| 항목 | 값 |
| --- | --- |
| Cloudflare 계정 | ckstn1234@gmail.com (account id `cc950e218fd9f56b4a3563969bddcad5`) |
| 프로젝트 | `higher-club` |
| 운영 주소 | https://higher-club.pages.dev |
| 현재 배포 | v16 (Production, 2026-11-29 15:03 KST) |
| 캐시 버전 | `higher-v16-2026-11-29` |
| 업로드한 파일 | index.html, sw.js, manifest.json, logo.png, logo-mark.png, icon-192.png, icon-512.png, apple-touch-icon.png, README.md (9개) |
| 소스 | `work/higher-suggestion-box-live/` 커밋 `84dba91`, `work/higher-pages.zip` |
| 검증 | 배포본 `/` 응답 sha256 `14084f73…` = GitHub Pages·로컬 index.html, sw.js sha256 `f0d179a8…`, `VERSION` `higher-v16-2026-11-29`, 브라우저 서비스 워커 제어·캐시 키 `higher-v16-2026-11-29` 확인 |

## v16에 들어간 변경 (2026-11-29 15:03)

1. **새 익명 건의 → 운영진 폰 푸시 연결** — `submitSuggestion()`이 `submit_suggestion` RPC 응답의 건의 id로 `POST /functions/v1/send-highroll-push`(`{ kind: "new_suggestion", suggestion_id }`)를 anon 키로 호출한다(실패해도 접수는 성공 처리). 서버는 `suggestion_id`가 3분 이내 실제 건인지 확인하고 `suggestion_push_log`로 한 번만 발송한다.
2. **운영진 알림 딥링크** — 서비스 워커가 연 `?tab=admin`(또는 `#admin`)으로 들어오면, 운영진 로그인 상태에서 곧바로 `건의함 관리` 탭으로 이동한다(회원 뷰 중이었어도 운영진 뷰로 복귀). 비로그인은 로그인 화면으로 안내.
3. **`sw.js` v16** — `VERSION`을 올리고, `new_suggestion` 타입 푸시에 `d.url`이 없으면 `./?tab=admin`으로 여는 기본값 추가(기존 `?hrpost=` 로직 그대로).
4. **문구** — `건의함 관리` 안내를 “새 건의는 운영진 폰 알림(🔔에서 켜기)과 텔레그램으로도 갑니다.”로 수정.

## 확인한 것 (라이브)

- Cloudflare `/?cb=` 응답이 로컬 `index.html`과 **같은 바이트**(sha256 `14084f73…`), `sw.js`도 `f0d179a8…` 동일. GitHub Pages도 같은 바이트. 배포 후 브라우저에서 서비스 워커 제어(`controller`)·캐시 키 `higher-v16-2026-11-29` 확인.
- 비로그인 상태에서 화면으로 익명 건의 1건 제출 → 접수 성공 화면 + `suggestion_push_log`에 `recipients=1, subscriptions=0` 행 생성(= 운영진 푸시 호출까지 실제로 나감). 테스트 건의는 삭제.
- 운영진(`admin`) 로그인 후 `?tab=admin`·`#admin` 진입 → `회원 뷰` 상태에서도 운영진 뷰로 돌아와 `건의함 관리` 탭이 열림.
- 백엔드 E2E(`db/suggestion_push_e2e_test.py`, 27/27 PASS): 비로그인 anon 호출 → 운영진 구독에만 발송, 실제 암호문 복호화로 제목/본문/URL/tag 확인, 같은 id 재호출 차단, 없는 id 404·형식오류 400·3분 지난 건의 400, 만료(410) 구독 자동 삭제.
- 남은 확인(사용자 기기 필요): 아이폰 홈 화면 앱에서 🔔 → `이 기기에서 알림 받기`를 눌러 구독을 만든 뒤, 다른 사람이 건의를 보내면 잠금화면 알림이 오는지. 이 자동화 브라우저는 알림 권한이 `denied`라 구독 생성·실수신을 대신 확인할 수 없다.

## 앞으로 고칠 때 (수동 업로드)

1. `work/higher-suggestion-box-live/`의 파일을 고치고 `sw.js`의 `VERSION`을 올린다.
2. 사이트 루트 기준으로 zip을 만든다 (`index.html`이 zip 루트에 오도록).
3. Cloudflare 대시보드 → Workers & Pages → `higher-club` → Create deployment → zip 업로드 → Save and deploy.

GitHub Pages(`ckstn1234-hash.github.io/higher-suggestion-box/`)와는 별개 사이트이므로, 홈 화면에 추가한 앱도 기기에서 서로 다른 앱으로 잡힌다(저장 데이터·세션·캐시 공유 안 됨).

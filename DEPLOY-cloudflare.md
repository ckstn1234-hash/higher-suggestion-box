# Cloudflare Pages 배포 정보

2026-11-29 배포 (Direct Upload, 무료 플랜).

| 항목 | 값 |
| --- | --- |
| Cloudflare 계정 | ckstn1234@gmail.com (account id `cc950e218fd9f56b4a3563969bddcad5`) |
| 프로젝트 | `higher-club` |
| 운영 주소 | https://higher-club.pages.dev |
| 현재 배포 | v15 (Production, 2026-11-29 14:49 KST) |
| 캐시 버전 | `higher-v15-2026-11-29` |
| 업로드한 파일 | index.html, sw.js, manifest.json, logo.png, logo-mark.png, icon-192.png, icon-512.png, apple-touch-icon.png, README.md (9개) |
| 소스 | `work/higher-suggestion-box-live/` 커밋 `6a43168` (배포본 index.html·sw.js·README 는 `c0ddd2c` 기준), `work/higher-pages.zip` |
| 검증 | 배포본 `/` 응답 sha256 `8a5e45d3…` = GitHub Pages·로컬 index.html, sw.js sha256 `14af36b3…`, `VERSION` `higher-v15-2026-11-29`, `push`/`notificationclick` 등록, 캐시 키 `higher-v15-2026-11-29` |

## v15에 들어간 변경 (2026-11-29 14:49)

1. **`sw.js` v15** — 캐시·fetch 전략은 그대로 두고 `VERSION`만 올린 뒤, `push`(잠금화면 알림 표시)와 `notificationclick`(해당 글로 이동, `?hrpost=<글 id>#highroll`) 핸들러를 병합.
2. **🔔 알림함 + 이 기기 웹 푸시** — 헤더 알림 버튼과 미읽음 배지(`highroll_unread_count`), 알림 목록(누가 글/댓글에서 태그했는지·미리보기·시각·미읽음 강조), 클릭 시 읽음 처리 후 HighRoll 해당 글로 이동·강조, 모두 읽음, 푸시 켜기/끄기와 기기 상태(허용/차단/iOS 홈 화면 필요) 표시.
3. **@태그 알림 발송 연결** — 글 작성·수정, 댓글 작성 시 본문의 `@이름`을 명단 기준으로 추출해 `send-highroll-push` 호출(실패해도 글·댓글은 성공 처리).
4. **점수 기록 확인창** — `submitScore()`가 저장 전에 날짜·행사명·회원명·게임 1~4·합계·평균을 요약해 확인을 받는다(취소 시 저장 안 함).

## 확인한 것 (라이브)

- Cloudflare `/?cb=` 응답이 로컬 `index.html`과 **같은 바이트**(sha256 `8a5e45d3d65d8c1d…`), `sw.js`도 `14af36b3…` 동일. 배포 후 브라우저에서 서비스 워커 등록·제어(`controller`)와 캐시 키 `higher-v15-2026-11-29` 확인.
- GitHub Pages(같은 파일): 390×844 iframe에서 헤더 `⤓ · 🔔(배지 1) · 정영수`가 한 줄에 겹침·줄바꿈 없이 표시, 문서 가로 스크롤 없음.
- 2계정 실제 사용: 이원행(`hrpush_a`)이 `@정영수` 글 → `highroll_notifications` 1건 + `send-highroll-push` 200, 댓글 → 1건 더. 정영수(`hrpush_b`)로 로그인하니 배지 `2` → 글 알림 클릭 시 읽음(`is_read=true`, 배지 `1`) + HighRoll 해당 글로 이동, `모두 읽음` 후 두 건 모두 읽음·배지 사라짐.
- 점수 확인창: 취소 시 시트 변화 0건(122행 그대로), 확인 시 `score_add` 호출이 실제로 나가고 시트 응답(회원명 데이터 확인 규칙 위반)이 모달에 표시됨.
- 테스트 계정 2개·게시글·댓글·알림은 모두 삭제(현재 `admin` 1계정, HighRoll 글 0·알림 0·구독 0·Storage 0건).

## 앞으로 고칠 때 (수동 업로드)

1. `work/higher-suggestion-box-live/`의 파일을 고치고 `sw.js`의 `VERSION`을 올린다.
2. 사이트 루트 기준으로 zip을 만든다 (`index.html`이 zip 루트에 오도록).
3. Cloudflare 대시보드 → Workers & Pages → `higher-club` → Create deployment → zip 업로드 → Save and deploy.

GitHub Pages(`ckstn1234-hash.github.io/higher-suggestion-box/`)와는 별개 사이트이므로, 홈 화면에 추가한 앱도 기기에서 서로 다른 앱으로 잡힌다(저장 데이터·세션·캐시 공유 안 됨).

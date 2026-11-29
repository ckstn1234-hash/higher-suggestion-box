# Cloudflare Pages 배포 정보

2026-11-29 배포 (Direct Upload, 무료 플랜).

| 항목 | 값 |
| --- | --- |
| Cloudflare 계정 | ckstn1234@gmail.com (account id `cc950e218fd9f56b4a3563969bddcad5`) |
| 프로젝트 | `higher-club` |
| 운영 주소 | https://higher-club.pages.dev |
| 현재 배포 | v13 (Production, 2026-11-29 14:0x KST) |
| 이전 배포 | https://dee33222.higher-club.pages.dev (v12) |
| 캐시 버전 | `higher-v13-2026-11-29` |
| 업로드한 파일 | index.html, sw.js, manifest.json, logo.png, logo-mark.png, icon-192.png, icon-512.png, apple-touch-icon.png, README.md (9개) |
| 소스 | `work/higher-suggestion-box-live/` 커밋 `dbd7ccb` → 이후 문서 커밋까지 반영, `work/higher-pages.zip` |

## v13에 들어간 변경 (2026-11-29 14:0x)

**불러오기 속도** — 탭을 열면 저장해 둔 화면을 먼저 그리고(0~10ms) 뒤에서 최신을 확인한다.

- 각 탭 응답을 `localStorage` `higher.cache.v3` 에 `역할:아이디` 별로 저장. 탭 진입 시 캐시로 즉시 렌더 → 최신 API 응답이 **내용상 달라졌을 때만** 다시 렌더(`JSON.stringify` 비교, 같으면 DOM을 건드리지 않아 깜박임·스크롤 튐 없음).
- 화면 위쪽 오른쪽에 작은 `최신 자료 확인 중` 표시(끝나면 사라짐).
- 로그인·세션 복원 뒤 0.8초 뒤 역할에 맞는 탭 자료를 `bootstrap` **한 번의 요청**으로 미리 받아 캐시에 채운다(운영진 7종, 일반 회원 3종). 회원관리용 계정 목록만 Supabase RPC로 따로 받아 캐시.
- 쓰기(빠른 입력·직접 입력·선택 삭제·회원 저장·점수 입력·티어 저장/계산·회비 설정·계정 역할/탈퇴) 뒤에는 관련 캐시를 즉시 무효화하고 최신으로 다시 채운다. 로그아웃 시 캐시 전체 삭제.
- 앱이 켜진 채로 20초마다 도는 건의함 폴링도 캐시를 갱신한다.

**서버(Apps Script v4.0.0)**

- 실행 1회당 `SpreadsheetApp.openById` 1회(메모). 이전에는 조회 하나에 2~5회 열었다.
- 조회 결과(roster·scores·tiers·members·accounting·dues·stats)를 `CacheService` 120초 캐시.
- `bootstrap` 액션: 여러 조회를 한 번의 요청으로 묶어 반환(부분 조회 권한은 서버가 검사).
- 쓰기 액션이 성공하면 `CACHE_VER` 를 올려 조회 캐시를 즉시 무효화.
- 토큰→역할 검증 결과를 120초 캐시(역할 변경은 최대 2분 뒤 반영).

## 실측 (2026-11-29, 배포본)

| 상황 | 이전(v12) | v13 |
| --- | --- | --- |
| 탭 전환(캐시 있음) | 1.5~3초 대기 | **2~11ms** (즉시 표시) |
| 탭 전환(캐시 없음 — 로그아웃 직후 첫 진입) | 1.5~3초 | 1.8초 |
| 조회 1건 서버 응답(웜) | 0.9~2.2초 | 0.08~0.23초 |
| 운영진 7종 묶음 조회 | 요청 7회 | 1회 1.1초(웜) |

## 확인한 것

- `https://higher-club.pages.dev/` 200, index.html sha256 `539c4802…` 로 GitHub Pages·로컬 파일과 동일
- `sw.js` 200, `higher-v13-2026-11-29`
- 배포본에서 운영진 로그인 → 회원관리 19명·계정 목록 정상, `최신 자료 확인 중` 표시 확인
- 기능 검증(입력·삭제·캐시 갱신)은 같은 바이트의 GitHub Pages 배포본에서 실제로 수행

## 앞으로 고칠 때 (수동 업로드)

1. `work/higher-suggestion-box-live/`의 파일을 고치고 `sw.js`의 `VERSION`을 올린다.
2. 사이트 루트 기준으로 zip을 만든다 (`index.html`이 zip 루트에 오도록).
3. Cloudflare 대시보드 → Workers & Pages → `higher-club` → Create deployment → zip 업로드 → Save and deploy.

GitHub Pages(`ckstn1234-hash.github.io/higher-suggestion-box/`)와는 별개 사이트이므로, 홈 화면에 추가한 앱도 기기에서 서로 다른 앱으로 잡힌다(저장 데이터·세션·캐시 공유 안 됨).

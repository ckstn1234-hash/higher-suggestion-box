# HIGHER 볼링클럽 통합 웹앱

익명 건의함 + 회원/운영진 로그인 권한 분리 + `HIGHER볼링클럽 장부` 구글 스프레드시트 실시간 양방향 연동.

- **앱 주소**: https://ckstn1234-hash.github.io/higher-suggestion-box/
- 홈 화면에 추가하면 바탕화면의 **HIGHER 로고**로 앱처럼 열립니다(iOS Safari · Android Chrome · 삼성 인터넷).

## 화면과 권한

| 역할 | 볼 수 있는 메뉴 |
| --- | --- |
| 비로그인 | 익명 건의 작성 (작성자 정보 저장 없음 · 실시간 알림: 텔레그램 + 운영진 폰 푸시) |
| 일반 회원 `member` | 회원 명단(이름·직책만), 점수관리(읽기), 티어(읽기), **회계 요약(총수입·총지출·현재 잔액 3개 숫자만)**, HighRoll(글·댓글·좋아요·@태그), 익명 건의 |
| 운영진 `admin` | 건의함 관리, 회원관리(전체 정보·웹앱 계정 역할), 회계장부(조회·명령어 입력), 미납회비, 점수 입력(기록 전 확인창), 티어 관리(기준점수·재계산 + **회원별 티어 현황**: 티어별 인원, 이름 검색, 개별 게임수·티어 수정), 통계요약, HighRoll, 익명 건의 |

운영진 메뉴는 일반 회원 화면에서 **UI에 아예 그려지지 않고**, 같은 요청을 직접 보내도 Apps Script 백엔드가 `profiles.role` 을 확인해 403으로 막습니다.

## 구성

| 부분 | 역할 |
| --- | --- |
| `index.html` | 화면 전체(단일 파일 SPA). GitHub Pages 배포 |
| `manifest.json` · `sw.js` | PWA(홈 화면 추가·오프라인 셸) |
| `logo.png` 등 | HIGHER 공식 로고와 아이콘 (192/512/apple-touch) |
| Supabase `public.profiles` | 계정별 아이디·역할(member/admin). 본인 행만 읽기 가능(RLS) |
| Supabase `public.my_profile` / `admin_list_accounts` / `admin_set_role` | 역할 확인·계정 목록·역할 변경 RPC |
| Supabase `public.submit_suggestion` | 익명 건의 제출 + 실시간 텔레그램 알림 |
| Supabase `public.admin_suggestions` / `admin_suggestion_update` | 운영진 건의함 관리 RPC |
| Supabase `public.suggestion_comments` (+ `admin_suggestion_comment_add` / `admin_suggestion_comment_delete`) | 건의 1건마다 **운영진이 각자 남기는 의견(댓글)**. RLS·권한으로 일반 회원·비로그인은 접근 불가, 작성자 표시명은 저장 시점 `profiles.member_name`(없으면 `username`, 그것도 없으면 `운영진`)으로 서버가 확정 |
| Supabase `highroll_posts` · `highroll_comments` · `highroll_likes` | HighRoll 게시판(사진·캡션·좋아요·댓글·@태그) |
| Supabase `push_subscriptions` · `highroll_notifications` · `suggestion_push_log` + Edge Function `send-highroll-push` | @태그·새 익명 건의 폰 알림(웹 푸시)과 인앱 🔔 알림함 (규격: `work/higher-suggestion-webapp/db/push_API.md`) |
| Google Apps Script 웹앱 (`HIGHER 장부 웹앱 API`) | 스프레드시트 읽기/쓰기. 요청마다 Supabase 토큰 검증 후 역할 확인. 일반 회원은 `roster`·`scores`·`tiers`·`member_accounting_summary`(총수입·총지출·현재 잔액만) 만 호출 가능 |
| 스프레드시트 `HIGHER볼링클럽 장부` | 실제 데이터 원본 (회원관리·회계장부·미납회비추적·점수관리·티어·통계요약) |

## 계정

- **초기 운영진 계정**: 아이디 `admin` / 비밀번호 `higher2026`
  (앱 → 로그인에서 그대로 입력. 첫 로그인 후 각자 아이디로 가입하고 역할을 넘기는 것을 권장)
- 회원가입은 아이디(영문 소문자·숫자·`_`·`-` 3~20자) + 비밀번호(6자 이상). 내부적으로 `아이디@higher.club` 형식의 이메일로 저장됩니다(실제 메일 발송 없음).
- 운영진은 **회원관리 → 웹앱 계정 역할**에서 다른 계정을 운영진/일반 회원으로 바꿀 수 있습니다. 본인 계정과 마지막 운영진은 바꿀 수 없습니다.

## 회계장부 빠른 입력

```
/회비 홍길동 10000      → 오늘 / 수입 / 회비 / 회원 홍길동 / 내역 "홍길동 회비" / 10000
/지출 운영비 10000      → 오늘 / 지출 / 운영비 / 내역 "운영비" / 10000
/수입 음료 5000         → 오늘 / 수입 / 음료 / 내역 "음료" / 5000
```

카테고리는 `회비, 음료, 상금(상품), 회식, 운영비, 기타` 중에서 자동 선택되고, 없는 카테고리는 `기타`로 들어갑니다. 잔액(G열)은 시트 수식이 그대로 계산합니다.

## HighRoll · @태그 알림

- **글**: 사진 최대 4장(1600px JPEG로 줄여 업로드) + 캡션, 좋아요, 댓글, 본인 글 수정, 본인·운영진 삭제(Storage 사진 동시 정리), `@회원` 태그(명단 칩 + 본문 강조).
- **🔔 알림함**(헤더): 로그인하면 안 읽은 개수를 `highroll_unread_count` RPC로 받아 빨간 숫자 배지로 보여 준다(HighRoll을 열 때·1분마다·앱으로 돌아올 때 갱신). 누르면 알림 목록이 열리고, 항목을 누르면 읽음 처리(`is_read=true`) 후 HighRoll의 해당 글로 이동해 잠깐 파란 테두리로 강조한다. `모두 읽음`도 지원.
- **폰 푸시**: 알림함 위 `이 기기에서 알림 받기`를 누르면(사용자 터치 안에서) 브라우저 권한 요청 → `pushManager.subscribe(VAPID)` → `push_subscriptions` 저장. 끄기는 구독 해지 + 행 삭제. iOS는 **홈 화면에 추가한 앱**에서만 동작하므로 안내 문구를 따로 보여 준다.
- **발송**: 글·댓글·글 수정이 저장되면 본문에서 `@이름`(명단 기준)을 뽑아 `POST /functions/v1/send-highroll-push`를 호출한다. 알림 호출이 실패해도 글·댓글 등록은 성공으로 둔다.
- **알림 클릭**: 서비스 워커(`sw.js` v16)가 `notificationclick`에서 `?hrpost=<글 id>#highroll`로 열어 해당 글로 바로 이동한다.

## 건의함 관리 · 운영진 의견(댓글)

- `건의함 관리`의 각 건의 카드 아래에 **운영진 의견** 영역이 있다. 운영진은 각자 자기 이름으로 의견을 남기고, 다른 운영진이 남긴 의견도 같은 자리에서 이름·시각과 함께 본다(오래된 순).
- 입력창은 `Enter` 또는 `등록` 버튼으로 올라가고 `Shift+Enter`는 줄바꿈이다. **본인 의견만** `삭제`(확인창)할 수 있다.
- 의견은 **운영진에게만** 보인다(일반 회원 화면에는 영역 자체가 없고, API·DB 직접 호출도 RLS로 막힌다).
- 기존 `suggestions.admin_note`(단일 메모)는 지우지 않고, 값이 있는 건은 의견 영역 아래 `이전 메모(읽기 전용)`로 함께 보여 준다.
- 20초 자동 갱신이 화면을 다시 그려도 **작성 중인 의견과 커서는 유지**된다.
- DB: `db/schema_v4_suggestion_comments.sql` (테이블·RLS·트리거·RPC).

## 프로필 사진 (v21)

로그인한 계정은 자기 프로필 사진을 올리고 바꿀 수 있다. 헤더 오른쪽 **계정 버튼**(이름/사진)을 누르면 열리는 내 정보에서 `프로필 사진 올리기`(사진이 있으면 `사진 변경`)와 `기본 이미지로`를 쓴다.

- **자동 압축**: 고른 사진을 가운데 기준 **정사각형**으로 잘라 **최대 512px**, WebP(브라우저가 WebP 저장을 지원하지 않으면 JPEG)로 줄여 올린다. 휴대폰 원본이 수 MB여도 보통 수십 KB다.
- **저장**: Supabase Storage `avatars` 버킷의 `avatars/<내 uid>/avatar-<시각>.webp` + `profiles.avatar_url`. 바꾸면 **옛 사진 파일은 지운다**. `기본 이미지로`는 DB 값을 비우고 파일도 지워 이름 첫 글자 아바타로 돌아간다.
- **권한**: 버킷은 공개 읽기(사진 표시용)지만, 쓰기·수정·삭제는 **자기 uid 폴더만** 가능하다(Storage RLS). `update_my_avatar()` RPC도 우리 버킷·본인 폴더 URL만 받는다(`BAD_AVATAR_URL`).
- **보이는 곳**: 헤더 계정 버튼(휴대폰 560px 이하에서는 사진만), HighRoll 글·댓글 작성자, 건의함 운영진 의견, 회원 명단. 사진이 없거나 로드에 실패하면 이름 첫 글자 아바타로 자동 대체된다.
- **DB**: `db/schema_v5_avatars.sql` (컬럼·버킷/RLS·RPC·`my_profile`·`highroll_author_names`·`member_avatars`·`admin_suggestions`).

## 새 익명 건의 → 운영진 폰 알림

- **발송**: 비로그인 회원이 건의를 보내면 `submit_suggestion` RPC 응답의 건의 id로 `POST /functions/v1/send-highroll-push`(`{ kind: "new_suggestion", suggestion_id }`)를 anon 키로 바로 호출한다. 실패해도 접수는 성공으로 둔다.
- **서버 검증**: 로그인 확인 대신 Edge Function(v5)이 `suggestions`에서 **최근 3분 이내 생성된 실제 건**인지 Service Role로 확인한다(없으면 404, 오래됐으면 400). 같은 건의 id는 `suggestion_push_log` 원장으로 **한 번만** 발송한다.
- **수신자**: `profiles.role = 'admin'` 운영진의 기기 구독(`push_subscriptions`) 전부. 일반 회원에게는 가지 않는다.
- **내용**: 제목 `HIGHER · 새 익명 건의`, 본문 `[운영] 건의 내용 첫 줄`(카테고리는 정기전/운영/회원/시설로 축약). 작성자 식별 정보는 만들지도 싣지도 않는다.
- **알림 클릭**: `https://higher-club.pages.dev/?tab=admin`으로 열려 운영진 로그인 상태면 곧바로 `건의함 관리` 탭이 뜬다(`#admin`도 동일, 회원 뷰 중이어도 운영진 뷰로 돌아온다).
- 텔레그램 `@HIGHERsexybot` 알림은 기존 그대로 함께 나간다.

## 점수 기록 확인창

운영진 `점수` 탭에서 **점수 기록**을 누르면 저장 전에 확인창이 뜬다 — 날짜, 행사명, 회원명, 게임 1~4 점수, 합계·평균을 보여 주고 **확인**을 눌렀을 때만 시트에 기록한다(취소하면 아무것도 저장되지 않음). 회원명은 시트 `점수관리` C열의 데이터 확인 규칙에 맞는 이름(명단)이어야 저장된다.

## Apps Script

- 프로젝트: **HIGHER 장부 웹앱 API** (`script.google.com`, 소유자 ckstn1234@gmail.com)
- 배포: 웹 앱 · 실행 계정 `나` · 액세스 권한 `모든 사용자`
- 코드 사본: `work/higher-suggestion-webapp/apps-script/Code.gs`
- 보안: 모든 POST 요청의 Supabase 액세스 토큰을 `https://<ref>.supabase.co/auth/v1/user` 로 검증하고, `profiles` 에서 역할을 읽어 `member` 에게는 명단(이름·직책)·점수·티어 읽기만 허용합니다. 토큰이 없거나 만료되면 `UNAUTHORIZED`.

## 불러오기 속도 (캐시)

탭을 열 때 1.5~3초씩 기다리지 않도록 **화면을 먼저 그리고 뒤에서 최신을 확인**한다.

| 단계 | 동작 |
| --- | --- |
| 탭 진입 | `localStorage`(`higher.cache.v3`)에 저장해 둔 지난 응답으로 **즉시(0~10ms)** 그린다 |
| 백그라운드 | 최신 API를 받아 오고, 내용이 실제로 달라졌을 때만 화면을 다시 그린다. 확인 중에는 화면 위쪽에 작은 `최신 자료 확인 중` 표시 |
| 미리 받기 | 로그인·세션 복원 직후 역할에 맞는 탭 자료를 `bootstrap`(1회 요청)으로 미리 받아 캐시에 채운다 |
| 무효화 | 입력·수정·삭제·점수·티어·회비 설정 뒤에는 관련 캐시를 즉시 버리고 최신 데이터로 다시 채운다 |
| 로그아웃 | 캐시를 통째로 비운다(계정 전환 시 다른 계정 자료가 보이지 않도록 캐시는 `역할:아이디` 별로 분리 저장) |

서버(Apps Script v4)도 실행 1회에 스프레드시트를 한 번만 열고, 조회 결과를 120초 `CacheService` 에 캐시하며, 쓰기가 생기면 캐시 세대를 올려 즉시 무효화한다. 토큰→역할 확인 결과도 120초 캐시하므로 **역할을 바꾸면 최대 2분 뒤 반영**된다.

## 로그인 유지 (토큰 갱신)

앱을 오래 두었다가 다시 열어도 로그인이 풀리지 않도록 다음을 지킨다(`index.html` 인증 구역).

- **갱신은 한 번에 하나만**: `refreshSession()`은 모듈 전역 `refreshPromise`로 감싸 동시 호출을 하나로 합친다. 같은 순간에 탭 복귀·알림 배지·데이터 조회가 갱신을 요청해도 `auth/v1/token` 요청은 1회만 나간다(Supabase refresh token 재사용 감지로 세션이 통째로 날아가는 것을 막는다).
- **일시 오류로 로그아웃하지 않는다**: 갱신 실패가 네트워크 단절·5xx·429면 세션을 남겨 두고 다음 시도에서 복구한다. Auth 서버가 400/401/403(토큰 무효·만료)을 돌려준 경우에만 `clearSession()`.
- **미리 갱신**: 앱으로 돌아올 때(`visibilitychange`)와 15분 간격 점검으로 액세스 토큰을 만료 전에 조용히 교체한다.

## 화면 확대 방지 (v20)

손가락으로 화면을 직접 확대(핀치 줌·더블탭 줌)하는 것만 막는다. 입력칸에 글자를 넣거나 로그인할 때의 동작(커서·선택·키보드)은 예전과 똑같다.

- **viewport**: `width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no, viewport-fit=cover` — 안드로이드(Chrome·삼성 인터넷)는 이 값으로 확대를 막는다.
- **CSS**: `html, body { touch-action: pan-x pan-y; -webkit-text-size-adjust: 100% }` — 더블탭 확대를 막고, 한 손가락 스크롤은 그대로 둔다.
- **JS**: iOS Safari는 `user-scalable=no`를 무시하므로 `gesturestart`·`gesturechange`·`gestureend`와 두 손가락 `touchmove`(`e.touches.length > 1`)만 `preventDefault()`로 취소한다. 한 손가락 터치·입력칸 커서·글자 선택·키보드는 손대지 않는다.
- **입력칸 글자 크기는 바꾸지 않았다** — iOS가 입력칸 포커스 때 자동으로 살짝 확대하는 동작은 그대로 남겨 두었다(입력할 때 불편하지 않게).

## 유지보수 메모

- **로그아웃은 기기 하나만**: 앱의 `logout()`은 `POST /auth/v1/logout?scope=local`로 그 기기의 세션만 끝낸다. scope를 빼면 Supabase 기본값(global)이라 **그 계정의 모든 기기(사용자 아이폰 포함) 로그인이 함께 풀린다**. 자동화 브라우저에서 세션을 정리할 때도 반드시 `scope=local`을 쓴다.

- Supabase 무료 플랜은 7일 정도 사용이 없으면 일시 중지됩니다. `POST /rest/v1/rpc/ping` 을 주기적으로 호출하면 계속 깨어 있습니다.
- Apps Script 코드를 바꾸면 **배포 → 배포 관리 → 수정 → 새 버전**으로 다시 배포해야 라이브에 반영됩니다.
- `index.html` 을 고친 뒤에는 같은 파일을 이 저장소에 다시 올리면 몇 분 안에 반영됩니다(서비스 워커 캐시는 버전 문자열 `VERSION` 을 올려 갱신).
- 로그인이 풀린다는 말이 나오면 먼저 `authfix` 같은 **미리보기 배포**(Preview name)로 그 기기와 같은 상황을 재현해 본다(운영진 계정으로는 테스트하지 않는다 — 다른 기기의 세션까지 끊길 수 있다).
- 화면이 이상하다고 느껴지면 브라우저 개발자도구에서 `localStorage.removeItem('higher.cache.v3')` 로 캐시만 비우면 된다(로그아웃과 같다).

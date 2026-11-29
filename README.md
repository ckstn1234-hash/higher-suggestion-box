# HIGHER 볼링클럽 통합 웹앱

익명 건의함 + 회원/운영진 로그인 권한 분리 + `HIGHER볼링클럽 장부` 구글 스프레드시트 실시간 양방향 연동.

- **앱 주소**: https://ckstn1234-hash.github.io/higher-suggestion-box/
- 홈 화면에 추가하면 바탕화면의 **HIGHER 로고**로 앱처럼 열립니다(iOS Safari · Android Chrome · 삼성 인터넷).

## 화면과 권한

| 역할 | 볼 수 있는 메뉴 |
| --- | --- |
| 비로그인 | 익명 건의 작성 (작성자 정보 저장 없음 · 텔레그램 `@HIGHERsexybot` 알림) |
| 일반 회원 `member` | 회원 명단(이름·직책만), 점수관리(읽기), 티어(읽기), 익명 건의 |
| 운영진 `admin` | 건의함 관리, 회원관리(전체 정보·웹앱 계정 역할), 회계장부(조회·명령어 입력), 미납회비, 점수 입력, 티어 관리·기준점수, 통계요약, 익명 건의 |

운영진 메뉴는 일반 회원 화면에서 **UI에 아예 그려지지 않고**, 같은 요청을 직접 보내도 Apps Script 백엔드가 `profiles.role` 을 확인해 403으로 막습니다.

## 구성

| 부분 | 역할 |
| --- | --- |
| `index.html` | 화면 전체(단일 파일 SPA). GitHub Pages 배포 |
| `manifest.json` · `sw.js` | PWA(홈 화면 추가·오프라인 셸) |
| `logo.png` 등 | HIGHER 공식 로고와 아이콘 (192/512/apple-touch) |
| Supabase `public.profiles` | 계정별 아이디·역할(member/admin). 본인 행만 읽기 가능(RLS) |
| Supabase `public.my_profile` / `admin_list_accounts` / `admin_set_role` | 역할 확인·계정 목록·역할 변경 RPC |
| Supabase `public.submit_suggestion` | 익명 건의 제출 + 텔레그램 알림 |
| Supabase `public.admin_suggestions` / `admin_suggestion_update` | 운영진 건의함 관리 RPC |
| Google Apps Script 웹앱 (`HIGHER 장부 웹앱 API`) | 스프레드시트 읽기/쓰기. 요청마다 Supabase 토큰 검증 후 역할 확인 |
| 스프레드시트 `HIGHER볼링클럽 장부` | 실제 데이터 원본 (회원관리·회계장부·미납회비추적·점수관리·티어·통계요약) |

## 계정

- **초기 운영진 계정**: 아이디 `admin` / 비밀번호 `higher2026`
  (앱 → 로그인에서 그대로 입력. 첫 로그인 후 각자 아이디로 가입하고 역할을 넘기는 것을 권장)
- 회원가입은 아이디(영문 소문자·숫자·`_`·`-` 3~20자) + 비밀번호(6자 이상). 내부적으로 `아이디@higher.club` 형식의 이메일로 저장됩니다(실제 메일 발송 없음).
- 운영진은 **회원관리 → 웹앱 계정 역할**에서 다른 계정을 운영진/일반 회원으로 바꿀 수 있습니다. 본인 계정과 마지막 운영진은 바꿀 수 없습니다.

## 회계장부 빠른 입력

```
/회비 김찬수 10000      → 오늘 / 수입 / 회비 / 회원 김찬수 / 내역 "김찬수 회비" / 10000
/지출 운영비 10000      → 오늘 / 지출 / 운영비 / 내역 "운영비" / 10000
/수입 음료 5000         → 오늘 / 수입 / 음료 / 내역 "음료" / 5000
```

카테고리는 `회비, 음료, 상금(상품), 회식, 운영비, 기타` 중에서 자동 선택되고, 없는 카테고리는 `기타`로 들어갑니다. 잔액(G열)은 시트 수식이 그대로 계산합니다.

## Apps Script

- 프로젝트: **HIGHER 장부 웹앱 API** (`script.google.com`, 소유자 ckstn1234@gmail.com)
- 배포: 웹 앱 · 실행 계정 `나` · 액세스 권한 `모든 사용자`
- 코드 사본: `work/higher-suggestion-webapp/apps-script/Code.gs`
- 보안: 모든 POST 요청의 Supabase 액세스 토큰을 `https://<ref>.supabase.co/auth/v1/user` 로 검증하고, `profiles` 에서 역할을 읽어 `member` 에게는 명단(이름·직책)·점수·티어 읽기만 허용합니다. 토큰이 없거나 만료되면 `UNAUTHORIZED`.

## 유지보수 메모

- Supabase 무료 플랜은 7일 정도 사용이 없으면 일시 중지됩니다. `POST /rest/v1/rpc/ping` 을 주기적으로 호출하면 계속 깨어 있습니다.
- Apps Script 코드를 바꾸면 **배포 → 배포 관리 → 수정 → 새 버전**으로 다시 배포해야 라이브에 반영됩니다.
- `index.html` 을 고친 뒤에는 같은 파일을 이 저장소에 다시 올리면 몇 분 안에 반영됩니다(서비스 워커 캐시는 버전 문자열 `VERSION` 을 올려 갱신).

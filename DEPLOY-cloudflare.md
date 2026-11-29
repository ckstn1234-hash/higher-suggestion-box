# Cloudflare Pages 배포 정보

2026-11-29 배포 완료 (Direct Upload, 무료 플랜).

| 항목 | 값 |
| --- | --- |
| Cloudflare 계정 | ckstn1234@gmail.com (account id `cc950e218fd9f56b4a3563969bddcad5`) |
| 프로젝트 | `higher-club` |
| 운영 주소 | https://higher-club.pages.dev |
| 현재 배포 | https://fbdf1585.higher-club.pages.dev (Production, main) |
| 이전 배포 | https://5fe4c1c1.higher-club.pages.dev (v10) |
| 캐시 버전 | `higher-v11-2026-11-29` |
| 업로드한 파일 | index.html, sw.js, manifest.json, logo.png, logo-mark.png, icon-192.png, icon-512.png, apple-touch-icon.png, README.md (9개) |
| 소스 | `work/higher-suggestion-box-live/` 커밋 `1039d78`, `work/higher-pages.zip` (index.html 해시 동일 확인) |

## 이번 배포에 들어간 변경

- 운영진 `회원관리` 회원 목록(데스크톱 표·모바일 카드)에서 전화번호를 `📞 010-…` 링크로 표시, 누르면 `홍길동님(010-…)에게 전화를 걸까요?` 확인창 후 `tel:`로 발신. 번호가 없거나 `-`면 일반 텍스트.
- 운영진 `회계장부` 빠른 입력(`/회비`·`/지출`·`/수입`)은 기록 전에 구분·내역·회원·금액 요약 확인창을 띄우고, 확인해야 시트에 기록.
- `sw.js` VERSION `higher-v11-2026-11-29`.

## 확인한 것

- `https://higher-club.pages.dev/` 200, index.html sha256 `a54c5c66…` 로컬 파일과 동일
- `sw.js` 200, `higher-v11-2026-11-29` / 서비스워커 activated, 캐시 `higher-v11-2026-11-29` 생성
- 배포본에서 함수 동작 확인: 전화번호 링크 생성(하이픈·공백·`+82` 처리, `-`/빈 값은 텍스트), 확인창 문구, 빠른 입력 요약 확인창(`구분: 지출 · 운영비 / 내역: 운영비 / 금액: 10,000원`)
- GitHub Pages(`https://ckstn1234-hash.github.io/higher-suggestion-box/`)도 같은 파일(해시 동일), Pages 빌드 `built`

## 이름 선택 경위

- 프로젝트 이름 `higher` 입력 시 대시보드가 `higher-1lh.pages.dev`처럼 임의 접미사를 붙여 안내 → `higher.pages.dev` 확보 불가
- brief의 2순위인 `higher-club`이 정확히 `higher-club.pages.dev`로 생성됨 → `higher-bowling`은 시도하지 않음

## 앞으로 고칠 때 (수동 업로드)

1. `work/higher-suggestion-box-live/`의 파일을 고치고 `sw.js`의 `VERSION`을 올린다.
2. 사이트 루트 기준으로 zip을 만든다 (`index.html`이 zip 루트에 오도록).
3. Cloudflare 대시보드 → Workers & Pages → `higher-club` → Create deployment → zip 업로드.

GitHub Pages(`ckstn1234-hash.github.io/higher-suggestion-box/`)와는 별개 사이트이므로, 홈 화면에 추가한 앱도 기기에서 서로 다른 앱으로 잡힌다(저장 데이터·세션 공유 안 됨).

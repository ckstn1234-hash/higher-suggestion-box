# Cloudflare Pages 배포 정보

2026-11-29 배포 (Direct Upload, 무료 플랜).

| 항목 | 값 |
| --- | --- |
| Cloudflare 계정 | ckstn1234@gmail.com (account id `cc950e218fd9f56b4a3563969bddcad5`) |
| 프로젝트 | `higher-club` |
| 운영 주소 | https://higher-club.pages.dev |
| 현재 배포 | https://dee33222.higher-club.pages.dev (Production, 2026-11-29 12:44 KST) |
| 이전 배포 | https://fbdf1585.higher-club.pages.dev (v11) |
| 캐시 버전 | `higher-v12-2026-11-29` |
| 업로드한 파일 | index.html, sw.js, manifest.json, logo.png, logo-mark.png, icon-192.png, icon-512.png, apple-touch-icon.png, README.md (9개) |
| 소스 | `work/higher-suggestion-box-live/` 커밋 `9b3c327`, `work/higher-pages.zip` |

## v12에 들어간 변경 (2026-11-29 12:4x)

- **빠른 입력 다건**: 여러 줄 textarea(3줄 높이). 한 줄에 한 건, 빈 줄 무시, 잘못된 줄은 `2번째 줄: 금액을 찾지 못했습니다` 식으로 줄 번호 안내 후 전체 중단.
- **확인창**: 총 N건 · 건별 요약(구분/카테고리/회원/내역/금액) + 수입·지출 합계 + 차액을 보여 주고 `정말 아래 N건을 입력할까요?` → 확인 후 기존 `quick_entry`를 **순차 호출**(진행 표시 `입력 중 2/3`), 완료 후 장부 1회 새로고침.
- **직접 입력 폼 다건**: `＋ 항목 추가`/행별 `삭제`, `일괄 입력 (N건)` 확인창. 1건이면 예전처럼 바로 기록.
- **선택 삭제**: 하단 리스트(데스크톱 표 + 모바일 카드)에 체크박스·전체 선택, 빨간 `선택 삭제 (N건)`(0건 비활성). 확인창 뒤 Apps Script `accounting_delete` 호출(행 번호+날짜+내역+금액 대조, 내림차순 삭제). 삭제 후 회계장부를 다시 읽고 미납회비·통계요약 캐시를 비워 다음 방문에 새 값이 보인다.
- 모바일 390px에서 날짜 입력은 `-webkit-appearance:none` 유지, 각 행은 2열(날짜·구분 / 세부유형·금액 / 회원·내역 전체 폭)로 겹침·가로 스크롤 없음.

## 확인한 것

- `https://higher-club.pages.dev/` 200, index.html sha256 `cecd78c6…` 로 GitHub Pages·로컬 파일과 동일
- `sw.js` 200, `higher-v12-2026-11-29`
- 배포본에서 로그인 화면·정적 자원 정상 로드, `accounting_delete` 문자열 포함 확인
- 기능 검증(입력·삭제·레이아웃)은 같은 바이트의 GitHub Pages 배포본에서 실제로 수행

## 앞으로 고칠 때 (수동 업로드)

1. `work/higher-suggestion-box-live/`의 파일을 고치고 `sw.js`의 `VERSION`을 올린다.
2. 사이트 루트 기준으로 zip을 만든다 (`index.html`이 zip 루트에 오도록).
3. Cloudflare 대시보드 → Workers & Pages → `higher-club` → Create deployment → zip 업로드 → Save and deploy.

GitHub Pages(`ckstn1234-hash.github.io/higher-suggestion-box/`)와는 별개 사이트이므로, 홈 화면에 추가한 앱도 기기에서 서로 다른 앱으로 잡힌다(저장 데이터·세션 공유 안 됨).

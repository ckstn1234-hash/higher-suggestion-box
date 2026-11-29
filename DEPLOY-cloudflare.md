# Cloudflare Pages 배포 정보

2026-11-29 배포 (Direct Upload, 무료 플랜).

| 항목 | 값 |
| --- | --- |
| Cloudflare 계정 | ckstn1234@gmail.com (account id `cc950e218fd9f56b4a3563969bddcad5`) |
| 프로젝트 | `higher-club` |
| 운영 주소 | https://higher-club.pages.dev |
| 현재 배포 | v14 (Production, 2026-11-29 14:30 KST) |
| 캐시 버전 | `higher-v14-2026-11-29` |
| 업로드한 파일 | index.html, sw.js, manifest.json, logo.png, logo-mark.png, icon-192.png, icon-512.png, apple-touch-icon.png, README.md (9개) |
| 소스 | `work/higher-suggestion-box-live/` 커밋 `ba6cf01`, `work/higher-pages.zip` |
| 검증 | 배포본 `index.html` sha256 `aaf24fc3…3f8e4` = GitHub Pages·로컬 파일과 동일, `sw.js` VERSION `higher-v14-2026-11-29` |

## v14에 들어간 변경 (2026-11-29 14:30)

1. **v13 CSS 깨짐 복구** — `@keyframes pulse` 블록의 닫는 중괄호 `}` 하나가 빠져 `<style>` 끝까지의 규칙(#modal, .sheet, #toasts, footer.foot 등)이 무효가 됐다. 그 결과 계정 모달이 오버레이로 덮이지 않고 페이지 하단에 노출되고, 푸터 로고가 `width:74px` 규칙을 잃어 원본 크기로 거대하게 보였다. → 중괄호 복구로 모두 해결.
2. **HighRoll 게시판 추가** (운영진 8개 탭 + 회원 탭 공통, 총 9개 탭) — 사진(최대 4장, 클라이언트에서 1600px JPEG 변환) + 캡션 작성, 피드, 좋아요, 댓글, 본인 글 수정, 본인·운영진 삭제(Storage 사진 동시 정리), `@회원` 태그(칩 목록·본문 강조).
3. **회원가입 연동** — ① 기존 회원(명단 드롭다운, 이미 연결된 이름은 `(가입됨)` 비활성) ② 신규 회원(이름·성별·생년월일·전화번호 → 회원관리 시트 자동 등록). 가입 후 프로필에 `member_name` 연결, 헤더·글 작성자·계정 카드에 실명 표시.
4. Supabase `profiles.member_name` 컬럼·RPC(`get_taken_member_names`, `set_my_member_name`, `highroll_author_names`) 추가, Apps Script v5(`signup_roster`, `signup_register_member`) 배포.

## 확인한 것 (라이브)

- 계정 모달이 어두운 배경 위에 정상적으로 뜨고 배경 스크롤이 막힘, 푸터 로고 `74px`(computed) — 1920px·390px(iframe) 모두 확인
- 390×844에서 문서 가로 스크롤 0(`scrollWidth == clientWidth`), 탭 5개가 한 줄, 날짜 입력칸이 카드 안쪽에 맞음
- HighRoll: 사진 업로드 → 좋아요/취소 → 댓글(@태그) → 본인 수정 → 운영진이 타인 글에 `수정` 버튼 없음(삭제만) → 삭제 시 Storage 사진까지 삭제(`storage.objects` 0건)
- 회원가입 2경로 실사용 검증 후 테스트 계정·시트 행·게시글 모두 삭제

## 앞으로 고칠 때 (수동 업로드)

1. `work/higher-suggestion-box-live/`의 파일을 고치고 `sw.js`의 `VERSION`을 올린다.
2. 사이트 루트 기준으로 zip을 만든다 (`index.html`이 zip 루트에 오도록).
3. Cloudflare 대시보드 → Workers & Pages → `higher-club` → Create deployment → zip 업로드 → Save and deploy.

GitHub Pages(`ckstn1234-hash.github.io/higher-suggestion-box/`)와는 별개 사이트이므로, 홈 화면에 추가한 앱도 기기에서 서로 다른 앱으로 잡힌다(저장 데이터·세션·캐시 공유 안 됨).

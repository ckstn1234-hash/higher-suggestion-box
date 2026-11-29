# Cloudflare Pages 배포 정보

2026-11-29 배포 완료 (Direct Upload, 무료 플랜).

| 항목 | 값 |
| --- | --- |
| Cloudflare 계정 | ckstn1234@gmail.com (account id `cc950e218fd9f56b4a3563969bddcad5`) |
| 프로젝트 | `higher-club` |
| 운영 주소 | https://higher-club.pages.dev |
| 현재 배포 | https://5fe4c1c1.higher-club.pages.dev (Production, main, 성공) |
| 업로드한 파일 | index.html, sw.js, manifest.json, logo.png, logo-mark.png, icon-192.png, icon-512.png, apple-touch-icon.png, README.md (9개) |
| 소스 | `work/higher-suggestion-box-live/` 커밋 `21210dd`, `work/higher-pages.zip` (해시 동일 확인) |

## 확인한 것

- `https://higher-club.pages.dev/` 200 (index.html 바이트 동일: sha256 `a1532f6d…efcdf5`)
- manifest.json / sw.js / 로고·아이콘 모두 200, 서비스 워커 `higher-v10-2026-11-29` 활성화 및 캐시 생성
- 로그인 화면 표시, 로그인 시 Supabase(`knsvyoofwzivcfpmcpet.supabase.co`)까지 실제 요청 도달(틀린 계정으로 "아이디 또는 비밀번호가 올바르지 않습니다." 응답 확인)
- Supabase `auth/v1/settings`가 `Access-Control-Allow-Origin: https://higher-club.pages.dev`로 응답 → 새 도메인에서 CORS 문제 없음

## 이름 선택 경위

- 프로젝트 이름 `higher` 입력 시 대시보드가 `higher-1lh.pages.dev`처럼 임의 접미사를 붙여 안내 → `higher.pages.dev` 확보 불가
- brief의 2순위인 `higher-club`이 정확히 `higher-club.pages.dev`로 생성됨 → `higher-bowling`은 시도하지 않음

## 앞으로 고칠 때 (수동 업로드)

1. `work/higher-suggestion-box-live/`의 파일을 고치고 `sw.js`의 `VERSION`을 올린다.
2. 사이트 루트 기준으로 zip을 만든다 (`index.html`이 zip 루트에 오도록).
3. Cloudflare 대시보드 → Workers & Pages → `higher-club` → Create deployment → zip 업로드.

GitHub Pages(`ckstn1234-hash.github.io/higher-suggestion-box/`)와는 별개 사이트이므로, 홈 화면에 추가한 앱도 기기에서 서로 다른 앱으로 잡힌다(저장 데이터·세션 공유 안 됨).

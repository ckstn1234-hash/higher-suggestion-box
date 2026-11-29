# HIGHER 볼링클럽 익명 건의함

회원은 링크 하나로 완전 익명 건의를 남기고, 운영진은 비밀번호로 잠긴 대시보드에서 실시간으로 확인·처리하는 웹앱입니다.

- **회원용**: `https://ckstn1234-hash.github.io/higher-suggestion-box/`
- **운영진용**: 같은 주소 뒤에 `#admin` (예: `.../higher-suggestion-box/#admin`)

## 구성

| 부분 | 역할 |
| --- | --- |
| `index.html` | 화면 전체(회원 작성 + 운영진 대시보드). GitHub Pages로 배포되는 정적 파일 |
| Supabase `public.submit_suggestion` | 회원 제출 RPC. DB 저장 후 텔레그램 알림 발송 |
| Supabase `public.admin_api` | 운영진 RPC. 비밀번호 검증 후 목록·상태·메모·삭제·비밀번호 변경 처리 |
| Supabase `public.suggestions` | 건의 테이블. RLS로 직접 조회·수정·삭제가 막혀 있고 RPC로만 접근 |
| Supabase `public.ping` | 주기적 접속 확인용(프로젝트 일시 중지 방지). `{"ok":true}` 반환 |
| Supabase Vault | 텔레그램 봇 토큰·chat id 보관 (프론트엔드에 노출되지 않음) |
| `db/schema.sql` | 위 테이블·함수·권한을 만든 SQL (다시 만들어야 할 때 참고) |

프론트엔드에 들어 있는 것은 Supabase **anon key** 뿐입니다. 이 키로는 `suggestions` 테이블을 직접 읽거나 쓸 수 없고,
위 두 RPC만 호출할 수 있습니다. 텔레그램 봇 토큰은 DB(Vault)와 함수 안에만 있습니다.

## 운영진 비밀번호

- 초기 비밀번호는 운영진에게 따로 전달했습니다.
- 바꾸려면 대시보드 오른쪽 위 **비밀번호** 버튼 → 새 비밀번호 입력 → 변경하기.
- 비밀번호를 잊었을 때는 Supabase 프로젝트 → SQL Editor 에서 아래를 실행합니다.

```sql
insert into private_admin.settings (key, value)
values ('admin_password_hash', extensions.crypt('새비밀번호', extensions.gen_salt('bf', 10)))
on conflict (key) do update set value = excluded.value;
```

## 텔레그램 알림

- 새 건의가 접수되면 `@HIGHERsexybot` 봇이 지정한 chat으로 `구분 · 접수시각 · 내용`을 보냅니다.
- 받는 사람을 바꾸려면 Supabase → SQL Editor:

```sql
select vault.update_secret(
  (select id from vault.secrets where name = 'telegram_chat_id'),
  '새 chat_id'
);
```

- 알림이 오지 않으면 SQL Editor에서 `select status_code, content from net._http_response order by created desc limit 5;` 로
  텔레그램 응답(200이면 정상)을 확인합니다.

## 화면 동작

- 관리 화면을 열어 두면 **5초마다 자동 갱신**되고, 새 건의가 오면 화면 상단 토스트 + 알림음 + (허용한 경우) 브라우저 알림이 뜹니다.
- 상태는 `접수 → 검토 중 → 완료` 세 단계이며, 운영진 메모는 회원에게 보이지 않습니다.
- 브라우저 알림은 iOS에서 홈 화면에 추가한 뒤에만 동작하는 경우가 많아, 확실한 알림은 텔레그램을 쓰는 것을 권장합니다.

## 유지보수 메모

- Supabase 무료 플랜은 7일 정도 사용이 없으면 프로젝트가 일시 중지됩니다. 주 2회 `ping` 함수를 호출하는
  예약 작업을 두면 계속 깨어 있습니다(호출 예: `POST /rest/v1/rpc/ping`).
- `index.html`을 고친 뒤에는 같은 파일을 이 저장소에 다시 올리면 몇 분 안에 반영됩니다.

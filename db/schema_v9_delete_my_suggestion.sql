-- HIGHER 볼링클럽 · '내 건의' 작성자가 자기 건의를 직접 삭제 (v33, 2026-12-01)
-- 대상 프로젝트: knsvyoofwzivcfpmcpet
--
-- 배경: 익명 건의는 작성자 계정을 저장하지 않으므로, 발급된 조회 코드가 곧 그 건의의 열쇠다.
--       운영진이 건의함 관리에서 지울 때와 똑같이, 코드를 가진 작성자도 자기 건의를 지울 수 있게 한다.
--       삭제는 AFTER DELETE 트리거(private_admin.trg_sheet_push)가 그대로 받아
--       구글 시트 'HIGHER 건의사항'의 해당 행도 함께 지운다. 댓글은 FK ON DELETE CASCADE 로 함께 지워진다.
--
-- 안전 규칙:
--  · 넘어온 코드를 대문자로 정규화해 **tracking_code 와 정확히 일치하는 행만** 지운다(부분 일치·LIKE 없음).
--  · 코드 형식이 다르면 아예 실행하지 않는다(22023).
--  · 코드가 없거나 이미 지워졌으면 deleted 0을 돌려주고 아무것도 지우지 않는다.
--  · 호출자는 anon·authenticated 모두 가능하지만, 돌려주는 값은 삭제 건수뿐이다(내용·존재 여부 노출 없음).

create or replace function public.delete_my_suggestion(p_code text)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'private_admin'
as $function$
declare
  v_code    text;
  v_deleted integer := 0;
begin
  v_code := upper(btrim(coalesce(p_code, '')));

  if v_code !~ '^HG-[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{4,10}$' then
    raise exception '조회 코드 형식이 올바르지 않습니다.' using errcode = '22023';
  end if;

  delete from public.suggestions s
   where s.tracking_code = v_code;
  get diagnostics v_deleted = row_count;

  return jsonb_build_object('ok', true, 'deleted', v_deleted);
end;
$function$;

revoke all on function public.delete_my_suggestion(text) from public;
grant execute on function public.delete_my_suggestion(text) to anon, authenticated;

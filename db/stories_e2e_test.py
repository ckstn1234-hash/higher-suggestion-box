#!/usr/bin/env python3
"""HighRoll 24시간 스토리 백엔드 E2E 검증 (2026-12-01, v27)

실제 Supabase 프로젝트(knsvyoofwzivcfpmcpet)에 임시 계정 3개(회원 A·B, 운영진)를 만들고
아래를 검증한 뒤 스스로 모두 정리한다(운영진 `admin`·`wnsgod7079` 계정은 로그인하지 않는다).

  1) 스토리 사진을 본인 폴더(<uid>/story-...)에 업로드 / 남의 폴더는 차단
  2) 스토리 INSERT: author_username 자동, expires_at = created_at + 24h (클라이언트가 보낸 값 무시)
  3) 활성 스토리는 다른 회원이 조회 / 비로그인은 조회 불가
  4) 만료된 스토리는 조회·조회기록 모두 불가
  5) 조회 기록: 본인 이름으로 1행(중복 무시), 내 기록만 SELECT
  6) highroll_story_viewers: 작성자만 호출(회원 FORBIDDEN, 비로그인 UNAUTHORIZED), 이름·사진 포함
  7) 삭제: 작성자 본인 가능, 남의 스토리는 회원 불가 / 임시 운영진 가능
  8) 정리: 스토리·조회기록·Storage 객체·임시 계정 흔적 0

실행: python3 db/stories_e2e_test.py
"""
import json
import os
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REF = "knsvyoofwzivcfpmcpet"
BASE = f"https://{REF}.supabase.co"

ENV_CANDIDATES = [os.path.join(ROOT, ".env.local"),
                  os.path.join(os.path.dirname(ROOT), "higher-suggestion-webapp", ".env.local")]


def load_pat():
    for p in ENV_CANDIDATES:
        if os.path.exists(p):
            with open(p) as f:
                for ln in f:
                    if ln.strip().startswith("SUPABASE_PAT="):
                        return ln.strip().split("=", 1)[1]
    raise SystemExit("SUPABASE_PAT 를 찾지 못했습니다")


PAT = load_pat()
SR = None
ANON = None
RESULTS = []

SUFFIX = os.urandom(3).hex()
ACCOUNTS = {
    "a": {"email": f"stqa{SUFFIX}a@higher.club", "pw": "StoryQA-2026!a", "username": f"stqa{SUFFIX}a", "member_name": "QA스토리A"},
    "b": {"email": f"stqa{SUFFIX}b@higher.club", "pw": "StoryQA-2026!b", "username": f"stqa{SUFFIX}b", "member_name": "QA스토리B"},
    "adm": {"email": f"stqa{SUFFIX}c@higher.club", "pw": "StoryQA-2026!c", "username": f"stqa{SUFFIX}c", "member_name": "QA스토리운영"},
}

PNG = bytes.fromhex(
    "89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c4"
    "890000000d4944415478da63fcffff3f0300050001a5f645400000000049454e44ae426082"
)


def check(name, cond, detail=""):
    RESULTS.append((name, bool(cond), detail))
    print(("PASS " if cond else "FAIL ") + name + (f"  [{detail}]" if detail else ""))


def req(method, url, body=None, headers=None, raw=None):
    h = dict(headers or {})
    data = raw
    if body is not None:
        data = json.dumps(body).encode()
        h["Content-Type"] = "application/json"
    r = urllib.request.Request(url, data=data, headers=h, method=method)
    try:
        with urllib.request.urlopen(r, timeout=60) as resp:
            txt = resp.read().decode(errors="replace")
            try:
                return resp.status, (json.loads(txt) if txt.strip()[:1] in '[{"' else txt)
            except Exception:
                return resp.status, txt
    except urllib.error.HTTPError as e:
        txt = e.read().decode(errors="replace")
        try:
            return e.code, json.loads(txt)
        except Exception:
            return e.code, txt[:400]


def mgmt(method, path, body=None):
    return req(method, "https://api.supabase.com" + path, body,
               {"Authorization": "Bearer " + PAT, "Content-Type": "application/json"})


def sql(q):
    st, res = mgmt("POST", f"/v1/projects/{REF}/database/query", {"query": q})
    if st >= 300:
        raise RuntimeError(f"SQL failed {st}: {res}")
    return res


def rest(method, path, body=None, token=None, key=None, raw=None, extra=None):
    tok = token or key or SR
    h = {"apikey": key or ANON, "Authorization": "Bearer " + tok, "Content-Type": "application/json"}
    if extra:
        h.update(extra)
    return req(method, BASE + path, body, h, raw=raw)


def rpc(fn, body, token=None, key=None):
    return rest("POST", "/rest/v1/rpc/" + fn, body or {}, token=token, key=key)


def login(acc):
    st, res = req("POST", BASE + "/auth/v1/token?grant_type=password",
                  {"email": acc["email"], "password": acc["pw"]},
                  {"apikey": ANON, "Content-Type": "application/json"})
    if st != 200 or "access_token" not in res:
        raise RuntimeError(f"login failed {acc['email']}: {st} {res}")
    return res["access_token"], res["user"]["id"]


def upload(path, token, content=PNG, ctype="image/png"):
    return rest("POST", "/storage/v1/object/highroll-images/" + path, token=token, raw=content,
                extra={"Content-Type": ctype, "x-upsert": "true"})


def remove_obj(path):
    return req("DELETE", BASE + "/storage/v1/object/highroll-images/" + path,
               headers={"apikey": SR, "Authorization": "Bearer " + SR})


def main():
    global SR, ANON
    st, ks = mgmt("GET", f"/v1/projects/{REF}/api-keys?reveal=true")
    SR = [k["api_key"] for k in ks if k["id"] == "service_role"][0]
    ANON = [k["api_key"] for k in ks if k["id"] == "anon"][0]

    users = []
    for role, acc in ACCOUNTS.items():
        st, res = req("POST", BASE + "/auth/v1/admin/users",
                      {"email": acc["email"], "password": acc["pw"], "email_confirm": True,
                       "user_metadata": {"username": acc["username"], "member_name": acc["member_name"]}},
                      {"apikey": SR, "Authorization": "Bearer " + SR, "Content-Type": "application/json"})
        assert st in (200, 201), (st, res)
        users.append(res["id"])

    tokA, uidA = login(ACCOUNTS["a"])
    tokB, uidB = login(ACCOUNTS["b"])
    tokC, uidC = login(ACCOUNTS["adm"])
    sql(f"update public.profiles set role='admin' where id = '{uidC}'::uuid;")
    check("준비: 임시 계정 3개 생성·로그인(한 명은 운영진)", uidA == users[0] and uidB == users[1] and uidC == users[2])

    # ── 1) Storage ──
    pathA = f"{uidA}/story-test-{SUFFIX}.png"
    st, res = upload(pathA, tokA)
    check("① A가 자기 폴더에 스토리 사진 업로드 200", st in (200, 201), f"{st} {str(res)[:100]}")
    st, res = upload(f"{uidB}/story-hack.png", tokA)
    check("① A가 B 폴더에 업로드 차단", st in (400, 401, 403), f"{st} {str(res)[:100]}")
    urlA = f"{BASE}/storage/v1/object/public/highroll-images/{pathA}"
    st, body = req("GET", urlA)
    check("① 공개 URL(비로그인) 읽기 200", st == 200)

    # ── 2) INSERT ──
    forged = "2099-01-01T00:00:00Z"
    st, rows = rest("POST", "/rest/v1/highroll_stories",
                    {"user_id": uidA, "image_url": urlA, "caption": "[QA] 스토리 " + SUFFIX, "expires_at": forged},
                    token=tokA, extra={"Prefer": "return=representation"})
    ok = st in (200, 201) and rows
    check("② A 스토리 등록 200", ok, f"{st} {str(rows)[:140]}")
    sid = rows[0]["id"] if ok else None
    if ok:
        r0 = rows[0]
        check("② author_username 자동 채움", r0.get("author_username") == ACCOUNTS["a"]["username"], r0.get("author_username"))
        from datetime import datetime, timedelta
        c = datetime.fromisoformat(r0["created_at"].replace("Z", "+00:00"))
        e = datetime.fromisoformat(r0["expires_at"].replace("Z", "+00:00"))
        check("② expires_at = created_at + 24h (보낸 값 무시)", abs((e - c) - timedelta(hours=24)) < timedelta(seconds=2),
              f"{r0['created_at']} → {r0['expires_at']}")

    st, rows = rest("POST", "/rest/v1/highroll_stories",
                    {"user_id": uidA, "image_url": urlA, "caption": "[QA] A 명의로 B가 올린 스토리"},
                    token=tokB, extra={"Prefer": "return=representation"})
    check("② B가 A 명의로 INSERT 차단", st in (400, 401, 403) or rows == [], f"{st} {str(rows)[:100]}")

    st, rows = rest("GET", "/rest/v1/highroll_stories?select=id,caption&id=eq." + str(sid), token=tokB)
    check("③ B가 A의 활성 스토리 조회 1건", st == 200 and len(rows) == 1, str(rows)[:120])
    st, rows = rest("GET", "/rest/v1/highroll_stories?select=id", key=ANON, token=ANON)
    check("③ 비로그인은 스토리 조회 불가(0건 또는 401)", st in (400, 401, 403) or rows == [], f"{st} {str(rows)[:80]}")

    # ── 5) 조회 기록 ──
    st, res = rest("POST", "/rest/v1/highroll_story_views", {"story_id": sid, "viewer_id": uidB}, token=tokB,
                   extra={"Prefer": "return=representation"})
    check("⑤ B가 조회 기록 남김 201", st in (200, 201), f"{st} {str(res)[:100]}")
    st, res = rest("POST", "/rest/v1/highroll_story_views", {"story_id": sid, "viewer_id": uidB}, token=tokB,
                   extra={"Prefer": "return=representation,resolution=ignore-duplicates"})
    check("⑤ 다시 봐도 오류 없음(중복 무시)", st in (200, 201), f"{st} {str(res)[:100]}")
    n = sql(f"select count(*) n from public.highroll_story_views where story_id='{sid}'::uuid and viewer_id='{uidB}'::uuid")[0]["n"]
    check("⑤ 조회 기록은 1행", n == 1, f"n={n}")

    st, rows = rest("POST", "/rest/v1/highroll_story_views", {"story_id": sid, "viewer_id": uidA}, token=tokB,
                    extra={"Prefer": "return=representation"})
    check("⑤ 남의 이름으로 조회 기록 차단", st in (400, 401, 403) or rows == [], f"{st} {str(rows)[:100]}")

    st, rows = rest("GET", f"/rest/v1/highroll_story_views?select=story_id,viewer_id&story_id=eq.{sid}", token=tokB)
    check("⑤ B는 자기 조회 기록만 SELECT", st == 200 and len(rows) == 1 and rows[0]["viewer_id"] == uidB, str(rows)[:120])

    st, rows = rest("GET", f"/rest/v1/highroll_story_views?select=viewer_id&story_id=eq.{sid}", token=tokA)
    check("⑤ A는 남의 조회 기록 직접 SELECT 불가(0건)", st == 200 and rows == [], f"{st} {str(rows)[:100]}")

    # ── 6) 조회자 목록 RPC ──
    st, res = rpc("highroll_story_viewers", {"p_story_id": sid}, token=tokA)
    okr = st == 200 and isinstance(res, list) and len(res) == 1 and res[0].get("viewer_id") == uidB
    check("⑥ 작성자 A: 조회자 목록 1명(B)", okr, f"{st} {str(res)[:160]}")
    if okr:
        check("⑥ 조회자 이름·사진 포함", res[0].get("member_name") == ACCOUNTS["b"]["member_name"], str(res[0])[:140])
    st, res = rpc("highroll_story_viewers", {"p_story_id": sid}, token=tokB)
    check("⑥ 일반 회원 B: FORBIDDEN", st >= 400 and "FORBIDDEN" in str(res), f"{st} {str(res)[:80]}")
    st, res = rpc("highroll_story_viewers", {"p_story_id": sid}, token=tokC)
    check("⑥ 임시 운영진: 조회 가능", st == 200 and len(res) == 1, f"{st} {str(res)[:100]}")
    st, res = rpc("highroll_story_viewers", {"p_story_id": sid}, token=ANON, key=ANON)
    check("⑥ 비로그인: UNAUTHORIZED", st >= 400 and "UNAUTHORIZED" in str(res), f"{st} {str(res)[:80]}")

    # ── 4) 만료 ──
    sql(f"update public.highroll_stories set expires_at = now() - interval '1 minute' where id = '{sid}'::uuid;")
    st, rows = rest("GET", "/rest/v1/highroll_stories?select=id&id=eq." + str(sid), token=tokB)
    check("④ 만료된 스토리는 조회 0건", st == 200 and rows == [], f"{st} {str(rows)[:80]}")
    st, res = rest("POST", "/rest/v1/highroll_story_views", {"story_id": sid, "viewer_id": uidA}, token=tokA,
                   extra={"Prefer": "return=representation"})
    check("④ 만료된 스토리에는 조회 기록 차단", st >= 400 or res == [], f"{st} {str(res)[:100]}")
    sql(f"update public.highroll_stories set expires_at = now() + interval '20 hours' where id = '{sid}'::uuid;")

    # ── 7) 삭제 ──
    st, rows = rest("DELETE", "/rest/v1/highroll_stories?id=eq." + str(sid), token=tokB,
                    extra={"Prefer": "return=representation"})
    check("⑦ 회원 B는 남의 스토리 삭제 불가(0건)", st == 200 and rows == [], f"{st} {str(rows)[:80]}")
    st, rows = rest("DELETE", "/rest/v1/highroll_stories?id=eq." + str(sid), token=tokC,
                    extra={"Prefer": "return=representation"})
    check("⑦ 운영진은 남의 스토리 삭제 가능(1건)", st == 200 and isinstance(rows, list) and len(rows) == 1, f"{st} {str(rows)[:100]}")

    # 본인 스토리 하나 더 만들어 본인 삭제 + 조회 기록 cascade 확인
    st, rows = rest("POST", "/rest/v1/highroll_stories",
                    {"user_id": uidA, "image_url": urlA, "caption": "[QA] 셀프 삭제"}, token=tokA,
                    extra={"Prefer": "return=representation"})
    sid2 = rows[0]["id"]
    rest("POST", "/rest/v1/highroll_story_views", {"story_id": sid2, "viewer_id": uidB}, token=tokB)
    st, rows = rest("DELETE", "/rest/v1/highroll_stories?id=eq." + str(sid2), token=tokA,
                    extra={"Prefer": "return=representation"})
    check("⑦ 본인 스토리 삭제 가능", st == 200 and len(rows) == 1, f"{st} {str(rows)[:100]}")
    n = sql(f"select count(*) n from public.highroll_story_views where story_id='{sid2}'::uuid")[0]["n"]
    check("⑦ 스토리 삭제 시 조회 기록도 함께 삭제(cascade)", n == 0, f"n={n}")

    # ── 8) 정리 ──
    sql(f"delete from public.highroll_stories where user_id in ('{uidA}'::uuid,'{uidB}'::uuid,'{uidC}'::uuid);")
    remove_obj(pathA)
    remove_obj(f"{uidB}/story-hack.png")
    for uid in users:
        req("DELETE", BASE + "/auth/v1/admin/users/" + uid, {"should_soft_delete": False},
            {"apikey": SR, "Authorization": "Bearer " + SR, "Content-Type": "application/json"})
    left = sql("select (select count(*) from public.profiles where id::text in ('%s')) p,"
               " (select count(*) from public.highroll_stories where user_id::text in ('%s')) s,"
               " (select count(*) from storage.objects where bucket_id='highroll-images' and name like '%s/%%') o"
               % ("','".join(users), "','".join(users), uidA))[0]
    check("⑧ 정리: 임시 계정·스토리·사진 파일 흔적 0", left["p"] == 0 and left["s"] == 0 and left["o"] == 0, str(left))

    passed = sum(1 for _, ok2, _ in RESULTS if ok2)
    print(f"\n=== {passed}/{len(RESULTS)} PASS ===")
    for name, ok2, detail in RESULTS:
        if not ok2:
            print("FAILED:", name, detail)
    return 0 if passed == len(RESULTS) else 1


if __name__ == "__main__":
    raise SystemExit(main())

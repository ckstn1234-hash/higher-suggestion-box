#!/usr/bin/env python3
"""계정 프로필 사진(avatar) 백엔드 E2E 검증 (2026-11-29, v21)

실제 Supabase 프로젝트(knsvyoofwzivcfpmcpet)에 임시 계정 2개를 만들고
아래를 검증한 뒤 스스로 모두 정리한다(운영진 `admin` 계정은 로그인하지 않는다).

  1) avatars 버킷 공개 읽기 / 본인 폴더 업로드 성공
  2) 남의 uid 폴더 업로드·삭제 차단 (Storage RLS)
  3) update_my_avatar: 본인 URL 저장, my_profile 반영
  4) update_my_avatar: 남의 폴더·다른 호스트·상위 경로 URL 거부
  5) highroll_author_names / member_avatars 에 avatar_url 포함
  6) HighRoll 글·댓글 데이터에 작성자 username(→사진 매핑) 확인
  7) admin_suggestions 의견에 author_avatar_url 포함
  8) 기본 이미지로(null) 초기화 → DB 비움 + 파일 삭제

실행: python3 db/avatar_e2e_test.py
"""
import json
import os
import urllib.error
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REF = "knsvyoofwzivcfpmcpet"
BASE = f"https://{REF}.supabase.co"

with open(os.path.join(ROOT, ".env.local")) as f:
    PAT = [ln.strip().split("=", 1)[1] for ln in f if ln.strip().startswith("SUPABASE_PAT=")][0]

SR = None
ANON = None
RESULTS = []

SUFFIX = os.urandom(3).hex()
ACCOUNTS = {
    "a": {"email": f"avqa{SUFFIX}@higher.club", "pw": "AvatarQA-2026!a", "username": f"avqa{SUFFIX}", "member_name": "QA사진A"},
    "b": {"email": f"avqb{SUFFIX}@higher.club", "pw": "AvatarQA-2026!b", "username": f"avqb{SUFFIX}", "member_name": "QA사진B"},
}

# 1x1 투명 PNG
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
    st, res = rest("POST", "/storage/v1/object/avatars/" + path, token=token, raw=content,
                   extra={"Content-Type": ctype, "x-upsert": "true"})
    return st, res


def remove(path, token):
    h = {"apikey": ANON, "Authorization": "Bearer " + (token or SR)}
    if token is None:
        h["apikey"] = SR
    return req("DELETE", BASE + "/storage/v1/object/avatars/" + path, headers=h)


def main():
    global SR, ANON
    st, ks = mgmt("GET", f"/v1/projects/{REF}/api-keys?reveal=true")
    SR = [k["api_key"] for k in ks if k["id"] == "service_role"][0]
    ANON = [k["api_key"] for k in ks if k["id"] == "anon"][0]

    users, posts, suggestions = [], [], []
    ids = {}

    for role, acc in ACCOUNTS.items():
        st, res = req("POST", BASE + "/auth/v1/admin/users",
                      {"email": acc["email"], "password": acc["pw"], "email_confirm": True,
                       "user_metadata": {"username": acc["username"], "member_name": acc["member_name"]}},
                      {"apikey": SR, "Authorization": "Bearer " + SR, "Content-Type": "application/json"})
        assert st in (200, 201), (st, res)
        users.append(res["id"])
        ids[role] = res["id"]

    tokA, uidA = login(ACCOUNTS["a"])
    tokB, uidB = login(ACCOUNTS["b"])
    check("준비: 임시 계정 2개 생성·로그인", uidA == ids["a"] and uidB == ids["b"])

    # ── 1) 업로드: 본인 폴더 ──
    pathA = f"{uidA}/avatar-test-a.png"
    st, res = upload(pathA, tokA)
    check("① A가 자기 폴더에 업로드 200", st in (200, 201), f"{st} {str(res)[:120]}")

    pathB = f"{uidB}/avatar-test-b.png"
    st, res = upload(pathB, tokB)
    check("① B가 자기 폴더에 업로드 200", st in (200, 201), f"{st} {str(res)[:120]}")

    urlA = f"{BASE}/storage/v1/object/public/avatars/{pathA}"
    st, body = req("GET", urlA)
    check("① 공개 URL(비로그인)로 읽기 200", st == 200 and isinstance(body, str) and len(body) > 0, f"{st}")

    # ── 2) 남의 폴더 차단 ──
    st, res = upload(f"{uidB}/hack-a.png", tokA)
    check("② A가 B 폴더에 업로드 차단(403)", st in (400, 401, 403), f"{st} {str(res)[:120]}")
    st, res = remove(f"{uidB}/avatar-test-b.png", tokA)
    check("② A가 B 파일 삭제 차단(403)", st in (400, 401, 403), f"{st} {str(res)[:120]}")
    st, res = remove(pathB, tokA)
    check("② (재확인) A가 B 파일 삭제 여전히 차단", st in (400, 401, 403), f"{st} {str(res)[:120]}")
    n = sql(f"select count(*) as n from storage.objects where bucket_id='avatars' and name like '%/{uidB}/%' or (bucket_id='avatars' and name='{pathB}')")[0]["n"]
    check("② B 파일은 남아 있음", n == 1, f"n={n}")

    # ── 3) update_my_avatar: 본인 URL 저장 ──
    st, res = rpc("update_my_avatar", {"p_avatar_url": urlA}, token=tokA)
    check("③ A 사진 저장 200", st == 200 and res.get("ok") is True, f"{st} {str(res)[:120]}")
    st, prof = rpc("my_profile", {}, token=tokA)
    check("③ my_profile 에 avatar_url 반영", prof.get("avatar_url") == urlA, str(prof)[:160])

    # ── 4) 잘못된 URL 거부 ──
    bad = [
        ("남의 폴더 URL", f"{BASE}/storage/v1/object/public/avatars/{uidB}/avatar-test-b.png"),
        ("다른 호스트", "https://evil.example.com/storage/v1/object/public/avatars/" + uidA + "/x.png"),
        ("상위 경로", f"{BASE}/storage/v1/object/public/avatars/{uidA}/../{uidB}/x.png"),
        ("하위 경로", f"{BASE}/storage/v1/object/public/avatars/{uidA}/sub/x.png"),
    ]
    for label, u in bad:
        st, res = rpc("update_my_avatar", {"p_avatar_url": u}, token=tokA)
        check(f"④ {label} 거부", st >= 400 and "BAD_AVATAR_URL" in str(res), f"{st} {str(res)[:80]}")
    st, prof = rpc("my_profile", {}, token=tokA)
    check("④ 거부 후에도 A 사진 그대로", prof.get("avatar_url") == urlA)

    st, res = rpc("update_my_avatar", {"p_avatar_url": urlA}, token=ANON, key=ANON)
    check("④ 비로그인 저장 차단", st in (400, 401, 403), f"{st} {str(res)[:80]}")

    # ── 5) 이름·사진 맵 ──
    st, names = rpc("highroll_author_names", {}, token=tokB)
    rowA = next((r for r in names if r.get("username") == ACCOUNTS["a"]["username"]), None)
    check("⑤ highroll_author_names 에 A avatar_url", st == 200 and rowA and rowA.get("avatar_url") == urlA,
          str(rowA)[:160])
    st, rows = rpc("member_avatars", {}, token=tokB)
    mA = next((r for r in rows if r.get("name") == ACCOUNTS["a"]["member_name"]), None)
    check("⑤ member_avatars 에 A 이름·사진", st == 200 and mA and mA.get("avatar_url") == urlA, str(mA)[:160])

    # ── 6) HighRoll 글·댓글 ──
    st, post = rest("POST", "/rest/v1/highroll_posts", {"user_id": uidA, "caption": "[QA] 프로필 사진 테스트 글"},
                    token=tokA, extra={"Prefer": "return=representation"})
    ok = st in (200, 201)
    check("⑥ A 글 작성", ok, f"{st} {str(post)[:120]}")
    if ok:
        post = post[0]
        posts.append(post["id"])
        check("⑥ 글 author_username 서버 확정(A)", post.get("author_username") == ACCOUNTS["a"]["username"], post.get("author_username"))
        st, cm = rest("POST", "/rest/v1/highroll_comments",
                      {"post_id": post["id"], "user_id": uidB, "author_username": ACCOUNTS["b"]["username"], "content": "[QA] 댓글" + SUFFIX},
                      token=tokB, extra={"Prefer": "return=representation"})
        check("⑥ B 댓글 작성", st in (200, 201), f"{st} {str(cm)[:120]}")
        st, feed = rest("GET", "/rest/v1/highroll_posts?select=" + urllib.parse.quote(
            "*,highroll_likes(user_id),highroll_comments(id,user_id,author_username,content,created_at)") + f"&id=eq.{post['id']}", token=tokB)
        check("⑥ 피드에서 글·댓글 작성자 아이디 확인",
              st == 200 and feed and feed[0]["author_username"] == ACCOUNTS["a"]["username"]
              and any(c["author_username"] == ACCOUNTS["b"]["username"] for c in feed[0].get("highroll_comments", [])),
              str(feed)[:200])

    # ── 7) 건의함 운영진 의견 사진 ──
    st, sug = rest("POST", "/rest/v1/suggestions", {"category": "회비 · 운영", "content": "[QA] 프로필 사진 테스트 건의" + SUFFIX})
    assert st in (200, 201), (st, sug)
    st, lst = rest("GET", "/rest/v1/suggestions?select=id&content=eq." + urllib.parse.quote("[QA] 프로필 사진 테스트 건의" + SUFFIX), token=SR)
    SID = lst[0]["id"]
    suggestions.append(SID)
    sql(f"update public.profiles set role='admin' where id = '{uidA}'::uuid;")
    st, c = rpc("admin_suggestion_comment_add", {"p_suggestion_id": SID, "p_content": "사진 있는 운영진 의견"}, token=tokA)
    check("⑦ A(임시 운영진) 의견 등록", st == 200 and c.get("ok") is True, f"{st} {str(c)[:120]}")
    st, lst = rpc("admin_suggestions", {}, token=tokA)
    item = next((i for i in (lst or {}).get("items", []) if i["id"] == SID), None)
    cmts = (item or {}).get("comments") or []
    check("⑦ admin_suggestions 의견에 author_avatar_url",
          bool(cmts) and cmts[0].get("author_avatar_url") == urlA, json.dumps(cmts, ensure_ascii=False)[:200])

    # ── 8) 기본 이미지로(초기화) ──
    st, res = rpc("update_my_avatar", {"p_avatar_url": None}, token=tokA)
    check("⑧ A 사진 초기화 200", st == 200 and res.get("avatar_url") is None, f"{st} {str(res)[:100]}")
    st, prof = rpc("my_profile", {}, token=tokA)
    check("⑧ my_profile avatar_url null", prof.get("avatar_url") in (None, ""), str(prof)[:140])
    st, res = remove(pathA, tokA)
    check("⑧ A 자기 파일 삭제 200", st in (200, 204), f"{st} {str(res)[:100]}")
    n = sql(f"select count(*) as n from storage.objects where bucket_id='avatars' and name='{pathA}'")[0]["n"]
    check("⑧ 삭제 후 오브젝트 행 없음(공개 URL은 CDN 캐시로 잠시 남을 수 있음)", n == 0, f"n={n}")

    # ── 정리 ──
    for pid in posts:
        sql(f"delete from public.highroll_posts where id = '{pid}'::uuid;")
    for sid in suggestions:
        sql(f"delete from public.suggestions where id = '{sid}'::uuid;")
    for p in (pathA, pathB):
        remove(p, None)
    for uid in users:
        req("DELETE", BASE + "/auth/v1/admin/users/" + uid, {"should_soft_delete": False},
            {"apikey": SR, "Authorization": "Bearer " + SR, "Content-Type": "application/json"})
    left = sql("select (select count(*) from public.profiles where id::text in ('%s')) p, (select count(*) from storage.objects where bucket_id='avatars' and (name like '%s/%%' or name like '%s/%%')) o" % ("','".join(users), uidA, uidB))
    check("정리: 임시 계정·사진 파일 흔적 0", left[0]["p"] == 0 and left[0]["o"] == 0, str(left))

    passed = sum(1 for _, ok, _ in RESULTS if ok)
    print(f"\n=== {passed}/{len(RESULTS)} PASS ===")
    for name, ok, detail in RESULTS:
        if not ok:
            print("FAILED:", name, detail)
    return 0 if passed == len(RESULTS) else 1


if __name__ == "__main__":
    raise SystemExit(main())

"""英文 App 商店文字：dump 現有各語言 title/short/full，或依 JSON 更新（只改有給的欄位）。
用法：play_listing_text.py <pkg> dump <out.json>
      play_listing_text.py <pkg> check|commit <in.json>   # {lang: {shortDescription?, fullDescription?, title?}}
check：開 edit、套用並驗證長度，最後刪掉 edit（不送出）。"""
import json, os, sys
from google.oauth2 import service_account
from googleapiclient.discovery import build

pkg, mode, path = sys.argv[1:4]
creds = service_account.Credentials.from_service_account_info(
    json.loads(os.environ["SA"]), scopes=["https://www.googleapis.com/auth/androidpublisher"])
ed = build("androidpublisher", "v3", credentials=creds, cache_discovery=False).edits()
edit = ed.insert(packageName=pkg, body={}).execute()["id"]
try:
    cur = {l["language"]: l for l in ed.listings().list(packageName=pkg, editId=edit).execute().get("listings", [])}
    if mode == "dump":
        json.dump(cur, open(path, "w"), ensure_ascii=False, indent=1)
        print("dumped", len(cur), "langs")
        ed.delete(packageName=pkg, editId=edit).execute(); sys.exit(0)
    new = json.load(open(path))
    lim = {"title": 30, "shortDescription": 80, "fullDescription": 4000}
    bad = 0
    for lang, f in new.items():
        if lang not in cur:
            print(lang, "不在現有語言，跳過"); continue
        body = {k: cur[lang].get(k, "") for k in ("title", "shortDescription", "fullDescription", "video")}
        for k, v in f.items():
            if len(v) > lim[k]:
                print(f"{lang} {k} 太長 {len(v)}>{lim[k]}"); bad += 1
            body[k] = v
        print(f"{lang}: " + ", ".join(f"{k}={len(v)}" for k, v in f.items()))
        if mode == "commit" and not bad:
            ed.listings().update(packageName=pkg, editId=edit, language=lang, body=body).execute()
    if mode != "commit" or bad:
        print("不送出（check 或有錯）", bad); ed.delete(packageName=pkg, editId=edit).execute(); sys.exit(1 if bad else 0)
    print("已 commit", ed.commit(packageName=pkg, editId=edit).execute().get("id"))
except SystemExit:
    raise
except Exception:
    try: ed.delete(packageName=pkg, editId=edit).execute()
    except Exception: pass
    raise

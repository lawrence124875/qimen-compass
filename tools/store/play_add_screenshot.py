"""在 Play 商店資訊各語言「手機截圖」最後加一張圖（只新增，不刪除／取代）。

用法：play_add_screenshot.py <pkg> <圖檔資料夾> <檔名> <check|commit>
- 圖檔資料夾下是 <lang>/<檔名>（lang = en、zh、zh_Hans、ja…）。
- 只處理「已經有自己手機截圖」的語言（沒有的語言會沿用預設語言，加一張會變成只剩一張）。
- 已有同尺寸 8 張（上限）或已經加過（sha1 相同）就跳過。
- check：開 edit、列出現況，最後刪掉 edit（不 commit，不影響審查中的版本）。
"""
import hashlib, json, os, sys
from google.oauth2 import service_account
from googleapiclient.discovery import build
from googleapiclient.http import MediaFileUpload

pkg, folder, name, mode = sys.argv[1:5]
# FULL=1：還沒有自己截圖的語言，補上資料夾裡整組 1_…7_*.png（依檔名順序）
FULL = os.environ.get("FULL") == "1"
creds = service_account.Credentials.from_service_account_info(
    json.loads(os.environ["SA"]), scopes=["https://www.googleapis.com/auth/androidpublisher"])
svc = build("androidpublisher", "v3", credentials=creds, cache_discovery=False)
ed = svc.edits()

def local_for(lang):
    l = lang.lower()
    if l in ("zh-cn",): return "zh_Hans"
    if l.startswith("zh"): return "zh"
    return l.split("-")[0]

edit = ed.insert(packageName=pkg, body={}).execute()["id"]
plan = []
try:
    listings = ed.listings().list(packageName=pkg, editId=edit).execute().get("listings", [])
    for li in listings:
        lang = li["language"]
        imgs = ed.images().list(packageName=pkg, editId=edit, language=lang,
                                imageType="phoneScreenshots").execute().get("images", [])
        path = os.path.join(folder, local_for(lang), name)
        exists = os.path.exists(path)
        sha = hashlib.sha1(open(path, "rb").read()).hexdigest() if exists else ""
        dup = any(i.get("sha1") == sha for i in imgs)
        full = sorted(f for f in (os.listdir(os.path.join(folder, local_for(lang)))
                                  if os.path.isdir(os.path.join(folder, local_for(lang))) else [])
                      if f[:1].isdigit() and f.endswith(".png"))
        if not imgs and FULL and full:
            why = "沒有自己的截圖 → 補整組 " + ",".join(full)
            plan.extend((lang, os.path.join(folder, local_for(lang), f)) for f in full)
        elif not imgs: why = "沒有自己的截圖（沿用預設），跳過"
        elif not exists: why = "沒有對應圖檔，跳過"
        elif dup: why = "已經加過，跳過"
        elif len(imgs) >= 8: why = "已滿 8 張，跳過"
        else:
            why = "會加入"; plan.append((lang, path))
        print(f"{lang}: 現有 {len(imgs)} 張 → {why}")
    print(f"共 {len(plan)} 張會上傳（{len({l for l, _ in plan})} 個語言）")
    if mode != "commit":
        print("check 模式：不 commit，刪除 edit")
        ed.delete(packageName=pkg, editId=edit).execute()
        sys.exit(0)
    for lang, path in plan:
        r = ed.images().upload(packageName=pkg, editId=edit, language=lang, imageType="phoneScreenshots",
                               media_body=MediaFileUpload(path, mimetype="image/png")).execute()
        print(f"{lang}: 已上傳 {r['image']['id']}")
    res = ed.commit(packageName=pkg, editId=edit).execute()
    print("已 commit", res.get("id"))
except Exception:
    try:
        ed.delete(packageName=pkg, editId=edit).execute()
    except Exception:
        pass
    raise

#!/usr/bin/env python3
"""把 Wear OS 截圖上傳到 Play 商店資訊各語言（wear_screenshots.yml，upload=true 時）。
  SA=<服務帳戶 JSON> python3 tools/store/play_wear_images.py <截圖資料夾>
資料夾內每語一個子資料夾（App 語言代碼），對應 store/listing.json 的 play 欄；es-ES/es-US 用 es、pt-PT 用 pt-BR。
需先在 Play Console 加入 Wear OS 板型規格。"""
import json, os, sys, pathlib
from google.oauth2 import service_account
from googleapiclient.discovery import build
from googleapiclient.http import MediaFileUpload

PKG = 'com.lclab.qimen'
root = pathlib.Path(sys.argv[1])
listing = json.loads((pathlib.Path(__file__).resolve().parents[2] / 'store/listing.json').read_text(encoding='utf-8'))
src_of = {'es-ES': 'es', 'es-US': 'es', 'pt-PT': 'pt-BR'}

creds = service_account.Credentials.from_service_account_info(
    json.loads(os.environ['SA']), scopes=['https://www.googleapis.com/auth/androidpublisher'])
api = build('androidpublisher', 'v3', credentials=creds, cache_discovery=False)
edits = api.edits()
eid = edits.insert(packageName=PKG, body={}).execute()['id']
n = 0
for code, v in listing.items():
    if code.startswith('_'):
        continue
    d = root / src_of.get(code, code)
    shots = sorted(d.glob('[1-9]_*.png'))
    if not shots:
        print('::warning::', code, '沒有手錶截圖，略過')
        continue
    play = v['play']
    edits.images().deleteall(packageName=PKG, editId=eid, language=play, imageType='wearScreenshots').execute()
    for p in shots:
        edits.images().upload(packageName=PKG, editId=eid, language=play, imageType='wearScreenshots',
                              media_body=MediaFileUpload(str(p), mimetype='image/png')).execute()
    n += 1
    print(play, len(shots), '張')
edits.commit(packageName=PKG, editId=eid).execute()
print('::notice title=Play 商店資訊::Wear OS 截圖已更新', n, '個語言')

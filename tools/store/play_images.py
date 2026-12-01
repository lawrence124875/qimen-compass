#!/usr/bin/env python3
"""把商店截圖上傳到 Play 商店資訊（.github/workflows/store_screenshots.yml，upload=true 時）。

  SA=<服務帳戶 JSON> python3 tools/store/play_images.py test/store/goldens
每個 Play 語言（store/listing.json 的 play 欄）：刪掉舊的 phoneScreenshots → 依檔名順序上傳 1_…7_ 的 PNG；
主題圖片（0_feature.png）一併更新。es-ES/es-US 用 es、pt-PT 用 pt-BR 的圖。一次 edit 後 commit（隨商店資訊送審）。"""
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
for code, v in listing.items():
    if code.startswith('_'):
        continue
    play = v['play']
    d = root / src_of.get(code, code)
    shots = sorted(p for p in d.glob('[1-9]_*.png'))
    assert shots, f'{d} 沒有截圖'
    edits.images().deleteall(packageName=PKG, editId=eid, language=play, imageType='phoneScreenshots').execute()
    for p in shots:
        edits.images().upload(packageName=PKG, editId=eid, language=play, imageType='phoneScreenshots',
                              media_body=MediaFileUpload(str(p), mimetype='image/png')).execute()
    feat = d / '0_feature.png'
    if feat.exists():
        edits.images().deleteall(packageName=PKG, editId=eid, language=play, imageType='featureGraphic').execute()
        edits.images().upload(packageName=PKG, editId=eid, language=play, imageType='featureGraphic',
                              media_body=MediaFileUpload(str(feat), mimetype='image/png')).execute()
    print(play, len(shots), '張')
edits.commit(packageName=PKG, editId=eid).execute()
print('::notice title=Play 截圖::已更新', sum(1 for k in listing if not k.startswith('_')), '個語言')

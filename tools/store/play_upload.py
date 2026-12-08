#!/usr/bin/env python3
"""上傳 AAB 到 Play 測試軌（.github/workflows/play_upload.yml 呼叫）。

  SA=<服務帳戶 JSON> TRACKS=internal,alpha STATUS=draft python3 tools/store/play_upload.py app.aab
一次 edit：上傳 bundle → 每個測試軌指派同一 versionCode（版本資訊取自 store/release_notes.txt）→ commit。
STATUS=draft 時只存草稿，之後到 Play Console「發布總覽」送審。"""
import json, os, re, sys, pathlib
from google.oauth2 import service_account
from googleapiclient.discovery import build
from googleapiclient.http import MediaFileUpload

PKG = 'com.lclab.qimen'
aab = sys.argv[1]
tracks = [t.strip() for t in os.environ.get('TRACKS', 'internal,alpha').split(',') if t.strip()]
status = os.environ.get('STATUS', 'draft')
notes_src = pathlib.Path(__file__).resolve().parents[2] / 'store/release_notes.txt'
notes = [{'language': l, 'text': b} for l, b in re.findall(r'<([A-Za-z-]+)>\n(.*?)\n</\1>', notes_src.read_text(encoding='utf-8'), re.S)]
for n in notes:
    assert len(n['text']) <= 500, (n['language'], len(n['text']))

creds = service_account.Credentials.from_service_account_info(
    json.loads(os.environ['SA']), scopes=['https://www.googleapis.com/auth/androidpublisher'])
api = build('androidpublisher', 'v3', credentials=creds, cache_discovery=False)
edits = api.edits()
eid = edits.insert(packageName=PKG, body={}).execute()['id']
# 已上傳過（例如先存草稿、確認後再送審）：不重傳，直接用 Play 上既有的同一 versionCode（＝Build Android 的 run 編號）
existing = {str(x['versionCode']) for x in edits.bundles().list(packageName=PKG, editId=eid).execute().get('bundles', [])}
run = os.environ.get('RUN', '').strip()
# 手錶 AAB 的 versionCode＝1000000＋run（build_android.yml），測試軌名稱要用 wear: 前綴（例如 wear:internal）
if run and os.environ.get('WEAR') == 'true':
    run = str(1000000 + int(run))
if run and run in existing:
    code = run
    print('Play 已有 versionCode', code, '，不重新上傳')
else:
    b = edits.bundles().upload(packageName=PKG, editId=eid,
                               media_body=MediaFileUpload(aab, mimetype='application/octet-stream', resumable=True)).execute()
    code = str(b['versionCode'])
    print('上傳完成 versionCode', code)
for t in tracks:
    edits.tracks().update(packageName=PKG, editId=eid, track=t, body={
        'track': t,
        'releases': [{'versionCodes': [code], 'status': status, 'releaseNotes': notes}],
    }).execute()
    print('指派到', t, status)
# 草稿版本不會發布；此 app 未開「受管理的發布」，不能帶 changesNotSentForReview
edits.commit(packageName=PKG, editId=eid).execute()
print(f'::notice title=Play::versionCode {code} → {", ".join(tracks)}（{status}）')

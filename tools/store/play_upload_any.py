#!/usr/bin/env python3
"""把 LC Lab 其他 App 的 AAB 上傳到 Play（.github/workflows/play_upload_lclab.yml 呼叫）。

共用奇門的服務帳戶金鑰（Secret PLAY_SERVICE_ACCOUNT_JSON）；需該帳戶在 Play Console 對目標 App 有權限。
服務帳戶沒有正式版權限：先傳內部測試軌，再到 Play Console 正式版「從程式庫新增」並送審。
  SA=... PKG=com.lclab.qiangua TRACKS=internal STATUS=completed CHECK_ONLY=false python3 play_upload_any.py app.aab
"""
import json, os, socket, sys
socket.setdefaulttimeout(900)  # 120 MB 以上的 AAB 上傳會超過預設逾時
from google.oauth2 import service_account
from googleapiclient.discovery import build
from googleapiclient.errors import HttpError
from googleapiclient.http import MediaFileUpload

pkg = os.environ['PKG']
tracks = [t.strip() for t in os.environ.get('TRACKS', 'internal').split(',') if t.strip()]
status = os.environ.get('STATUS', 'completed')
draft_tracks = [t.strip() for t in os.environ.get('DRAFT_TRACKS', '').split(',') if t.strip()]  # 同一版另存草稿，不發布、不送審
check_only = os.environ.get('CHECK_ONLY', 'false') == 'true'

creds = service_account.Credentials.from_service_account_info(
    json.loads(os.environ['SA']), scopes=['https://www.googleapis.com/auth/androidpublisher'])
edits = build('androidpublisher', 'v3', credentials=creds, cache_discovery=False).edits()
eid = edits.insert(packageName=pkg, body={}).execute()['id']
codes = sorted(int(x['versionCode']) for x in edits.bundles().list(packageName=pkg, editId=eid).execute().get('bundles', []))
print(pkg, '可存取；Play 上最大 versionCode', codes[-1] if codes else None)
if check_only:
    edits.delete(packageName=pkg, editId=eid).execute()
    sys.exit(0)
b = edits.bundles().upload(packageName=pkg, editId=eid,
                           media_body=MediaFileUpload(sys.argv[1], mimetype='application/octet-stream', resumable=True)).execute()
code = str(b['versionCode'])
print('上傳完成 versionCode', code)


def assign(st):
    for t in tracks:
        edits.tracks().update(packageName=pkg, editId=eid, track=t, body={
            'track': t, 'releases': [{'versionCodes': [code], 'status': st}]}).execute()
        print('指派到', t, st)
    for t in draft_tracks:
        edits.tracks().update(packageName=pkg, editId=eid, track=t, body={
            'track': t, 'releases': [{'versionCodes': [code], 'status': 'draft'}]}).execute()
        print('存草稿到', t)


assign(status)
try:
    edits.commit(packageName=pkg, editId=eid).execute()
except HttpError as e:
    # 從沒發布過的 App 只收 draft 版本：改存草稿，再到 Play Console 按發布
    if status == 'draft' or 'draft' not in str(e).lower():
        raise
    print('App 還是草稿，改存草稿版本')
    status = 'draft'
    assign(status)
    edits.commit(packageName=pkg, editId=eid).execute()
print(f'::notice title=Play::{pkg} versionCode {code} → {", ".join(tracks)}（{status}）')

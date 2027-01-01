#!/usr/bin/env python3
"""把 LC Lab 其他 App 的 AAB 上傳到 Play（.github/workflows/play_upload_lclab.yml 呼叫）。

共用奇門的服務帳戶金鑰（Secret PLAY_SERVICE_ACCOUNT_JSON）；需該帳戶在 Play Console 對目標 App 有權限。
服務帳戶若在 Play Console 對該 App 有「發布到正式版」權限，TRACKS 可含 production（直接送審）；
沒有時先傳內部測試軌，再到 Play Console 正式版「從程式庫新增」並送審。
NOTES＝版本資訊檔（<zh-TW>…</zh-TW> 區塊，Play 語言標籤），有給就附在每個軌的版本上。
CHECK_ONLY=true 時不上傳；TRACKS 含 production 會另測能否改正式版（不提交）。
  SA=... PKG=com.lclab.qiangua TRACKS=internal STATUS=completed CHECK_ONLY=false NOTES=notes.txt python3 play_upload_any.py app.aab
"""
import json, os, re, socket, sys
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
notes = []
if os.environ.get('NOTES'):
    txt = open(os.environ['NOTES'], encoding='utf-8').read()
    notes = [{'language': l, 'text': b.strip()} for l, b in re.findall(r'<([A-Za-z-]+)>\s*\n(.*?)\n\s*</\1>', txt, re.S)]
    assert notes, '版本資訊檔沒有 <語言>…</語言> 區塊'
    for n in notes:
        assert len(n['text']) <= 500, (n['language'], len(n['text']))
    print('版本資訊', len(notes), '種語言')

creds = service_account.Credentials.from_service_account_info(
    json.loads(os.environ['SA']), scopes=['https://www.googleapis.com/auth/androidpublisher'])
edits = build('androidpublisher', 'v3', credentials=creds, cache_discovery=False).edits()
eid = edits.insert(packageName=pkg, body={}).execute()['id']
codes = sorted(int(x['versionCode']) for x in edits.bundles().list(packageName=pkg, editId=eid).execute().get('bundles', []))
print(pkg, '可存取；Play 上最大 versionCode', codes[-1] if codes else None)
if check_only:
    if 'production' in tracks:
        # 把正式版目前的內容原樣寫回並驗證，不提交：沒權限時 Play 會在這裡拒絕
        try:
            cur = edits.tracks().get(packageName=pkg, editId=eid, track='production').execute()
            edits.tracks().update(packageName=pkg, editId=eid, track='production',
                                  body={'track': 'production', 'releases': cur.get('releases', [])}).execute()
            edits.validate(packageName=pkg, editId=eid).execute()
            print('::notice title=Play::正式版權限 OK（可直接上架）')
        except HttpError as e:
            print('::error title=Play::沒有正式版權限', e.resp.status, str(e)[-200:])
            edits.delete(packageName=pkg, editId=eid).execute()
            sys.exit(1)
    edits.delete(packageName=pkg, editId=eid).execute()
    sys.exit(0)
b = edits.bundles().upload(packageName=pkg, editId=eid,
                           media_body=MediaFileUpload(sys.argv[1], mimetype='application/octet-stream', resumable=True)).execute()
code = str(b['versionCode'])
print('上傳完成 versionCode', code)


def assign(st):
    for t in tracks:
        edits.tracks().update(packageName=pkg, editId=eid, track=t, body={
            'track': t, 'releases': [dict({'versionCodes': [code], 'status': st}, **({'releaseNotes': notes} if notes else {}))]}).execute()
        print('指派到', t, st)
    for t in draft_tracks:
        edits.tracks().update(packageName=pkg, editId=eid, track=t, body={
            'track': t, 'releases': [dict({'versionCodes': [code], 'status': 'draft'}, **({'releaseNotes': notes} if notes else {}))]}).execute()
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

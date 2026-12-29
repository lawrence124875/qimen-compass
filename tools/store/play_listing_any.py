#!/usr/bin/env python3
"""把 LC Lab App 的商店文字與圖片寫進 Play 商店資訊（.github/workflows/play_listing_lclab.yml 呼叫）。

  SA=... PKG=com.lclab.chineseaudio MODE=text|images|all|show python3 play_listing_any.py <listing.json> [圖片資料夾] [512 圖示]
listing.json：{語言: {play: [Play 語言代碼…], title, short, full}}；圖片：<資料夾>/<語言>/0_feature.png、1_…8_*.png。
只存商店資訊，不送審：commit 帶 changesNotSentForReview；Play 拒絕這個參數時停下來，不改用會自動送審的方式
（ALLOW_PLAIN_COMMIT=true 才允許，限 App 還是草稿、從未送審時）。"""
import json, os, pathlib, socket, sys
socket.setdefaulttimeout(300)
from google.oauth2 import service_account
from googleapiclient.discovery import build
from googleapiclient.errors import HttpError
from googleapiclient.http import MediaFileUpload

pkg, mode = os.environ['PKG'], os.environ.get('MODE', 'show')
L = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding='utf-8'))
img = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else None
icon = sys.argv[3] if len(sys.argv) > 3 else None
creds = service_account.Credentials.from_service_account_info(
    json.loads(os.environ['SA']), scopes=['https://www.googleapis.com/auth/androidpublisher'])
e = build('androidpublisher', 'v3', credentials=creds, cache_discovery=False).edits()


def show(eid):
    d = e.details().get(packageName=pkg, editId=eid).execute()
    ls = e.listings().list(packageName=pkg, editId=eid).execute().get('listings', [])
    n = {x['language']: [len(e.images().list(packageName=pkg, editId=eid, language=x['language'], imageType=t).execute().get('images', []))
                         for t in ('icon', 'featureGraphic', 'phoneScreenshots')] for x in ls}
    print('預設語言', d.get('defaultLanguage'), '聯絡資料', bool(d.get('contactEmail')), bool(d.get('contactWebsite')))
    for x in ls: print(x['language'], x.get('title'), len(x.get('shortDescription', '')), len(x.get('fullDescription', '')), n[x['language']])
    print(f"::notice title=商店資訊::預設 {d.get('defaultLanguage')}；{len(ls)} 語；圖示/主題圖/截圖 " + ' '.join(f"{k}={'/'.join(map(str, v))}" for k, v in n.items()))
    print('::notice title=名稱::' + '｜'.join(f"{x['language']} {x.get('title')}" for x in ls))


eid = e.insert(packageName=pkg, body={}).execute()['id']
if mode == 'show':
    show(eid); e.delete(packageName=pkg, editId=eid).execute(); sys.exit(0)

d = e.details().get(packageName=pkg, editId=eid).execute()
new = {k: os.environ[v] for k, v in (('contactEmail', 'CONTACT_EMAIL'), ('contactWebsite', 'CONTACT_WEBSITE')) if os.environ.get(v) and not d.get(k)}
if new: e.details().patch(packageName=pkg, editId=eid, body=new).execute()


def put(code, kind, files):
    e.images().deleteall(packageName=pkg, editId=eid, language=code, imageType=kind).execute()
    for p in files:
        e.images().upload(packageName=pkg, editId=eid, language=code, imageType=kind,
                          media_body=MediaFileUpload(str(p), mimetype='image/png')).execute()


for lang, v in L.items():
    for code in v['play']:
        if mode in ('text', 'all'):
            assert len(v['title']) <= 30 and len(v['short']) <= 80 and len(v['full']) <= 4000, code
            e.listings().update(packageName=pkg, editId=eid, language=code, body={
                'language': code, 'title': v['title'], 'shortDescription': v['short'], 'fullDescription': v['full']}).execute()
        if mode in ('images', 'all'):
            shots = sorted((img / lang).glob('[1-8]_*.png')); feat = img / lang / '0_feature.png'
            assert 2 <= len(shots) <= 8 and feat.exists(), f'{lang} 圖片不齊'
            put(code, 'phoneScreenshots', shots); put(code, 'featureGraphic', [feat])
            if icon: put(code, 'icon', [icon])
        print(code, '完成', flush=True)
try:
    e.commit(packageName=pkg, editId=eid, changesNotSentForReview=True).execute()
except HttpError as x:
    msg = x.reason or ''
    print(f'::warning title=commit::{msg[:300]}')
    if 'changesNotSentForReview' not in msg or os.environ.get('ALLOW_PLAIN_COMMIT') != 'true':
        sys.exit('沒有存檔')
    e.commit(packageName=pkg, editId=eid).execute()
eid = e.insert(packageName=pkg, body={}).execute()['id']
show(eid); e.delete(packageName=pkg, editId=eid).execute()

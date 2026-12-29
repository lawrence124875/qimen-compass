#!/usr/bin/env python3
"""查服務帳戶對某 App 有哪些 Play 權限（不留下任何改動）。SA=... PKG=... python3 play_probe.py"""
import json, os, socket
socket.setdefaulttimeout(120)
from google.oauth2 import service_account
from googleapiclient.discovery import build
from googleapiclient.errors import HttpError
pkg = os.environ['PKG']
api = build('androidpublisher', 'v3', cache_discovery=False, credentials=service_account.Credentials.from_service_account_info(
    json.loads(os.environ['SA']), scopes=['https://www.googleapis.com/auth/androidpublisher']))


def t(name, f):
    try:
        r = f(); print('OK ', name, str(r)[:200])
    except HttpError as e:
        print('NG ', name, e.resp.status, str(e)[-260:])


ed = api.edits()
eid = ed.insert(packageName=pkg, body={}).execute()['id']
t('版本軌', lambda: [(x['track'], x.get('releases')) for x in ed.tracks().list(packageName=pkg, editId=eid).execute()['tracks']])
t('商店文字讀', lambda: ed.listings().list(packageName=pkg, editId=eid).execute())
t('商店文字寫（不提交）', lambda: ed.listings().update(packageName=pkg, editId=eid, language='en-US', body={
    'language': 'en-US', 'title': 'Learn Chinese: Audio Cruise', 'shortDescription': 'test', 'fullDescription': 'test'}).execute())
t('驗證', lambda: ed.validate(packageName=pkg, editId=eid).execute())
ed.delete(packageName=pkg, editId=eid).execute()
m = api.monetization()
t('訂閱讀', lambda: m.subscriptions().list(packageName=pkg).execute())
t('價格換算', lambda: len(m.convertRegionPrices(packageName=pkg, body={'price': {'currencyCode': 'USD', 'units': '1'}}).execute().get('convertedRegionPrices', {})))
t('一次性商品讀', lambda: m.onetimeproducts().list(packageName=pkg).execute())
t('舊版商品讀', lambda: api.inappproducts().list(packageName=pkg).execute())

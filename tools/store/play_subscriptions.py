#!/usr/bin/env python3
"""把 store/subscriptions.json 的訂閱名稱、福利、說明寫進 Play（.github/workflows/play_subscriptions.yml 呼叫）。

  SA=<服務帳戶 JSON> python3 tools/store/play_subscriptions.py
只更新 listings（不動價格與基本方案）。"""
import json, os, pathlib
from google.oauth2 import service_account
from googleapiclient.discovery import build

PKG = 'com.lclab.qimen'
PRODUCTS = {'qm_premium_monthly': 'monthly', 'qm_premium_yearly': 'yearly'}
data = json.loads((pathlib.Path(__file__).resolve().parents[2] / 'store/subscriptions.json').read_text(encoding='utf-8'))
data.pop('_note', None)

creds = service_account.Credentials.from_service_account_info(
    json.loads(os.environ['SA']), scopes=['https://www.googleapis.com/auth/androidpublisher'])
subs = build('androidpublisher', 'v3', credentials=creds, cache_discovery=False).monetization().subscriptions()

for pid, key in PRODUCTS.items():
    listings = []
    for lang, v in data.items():
        assert len(v[key]) <= 55 and len(v['benefits']) <= 4 and all(len(b) <= 40 for b in v['benefits']), lang
        listings.append({'languageCode': lang, 'title': v[key], 'benefits': v['benefits'], 'description': v['desc']})
    cur = subs.get(packageName=PKG, productId=pid).execute()
    print(pid, '目前語言：', [l['languageCode'] for l in cur.get('listings', [])])
    cur['listings'] = listings
    res = subs.patch(packageName=PKG, productId=pid, updateMask='listings',
                     regionsVersion_version='2022/02', body=cur).execute()
    print(pid, '更新後語言：', len(res.get('listings', [])), [l['languageCode'] for l in res['listings']])
print('::notice title=Play 訂閱::名稱與福利已更新')

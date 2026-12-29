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

# 與另一個 App 比對各國幣別：列出 Play 目前要求的幣別和來源不同的國家
src = os.environ.get('SRC')
if src:
    def mon(p):
        return f"{p.get('currencyCode')} {int(p.get('units', 0)) + p.get('nanos', 0) / 1e9:g}"
    def conv(u, n):
        r = m.convertRegionPrices(packageName=pkg, body={'price': {'currencyCode': 'USD', 'units': u, 'nanos': n}}).execute()
        print('換算版本', r.get('regionVersion'))
        return {k: mon(v['price']) for k, v in r['convertedRegionPrices'].items()}
    want = [conv('3', 990000000), conv('24', 990000000)]
    ref = {}
    for p in (src, 'com.lclab.qimen', 'com.lclab.tarot'):
        ref[p] = [{r['regionCode']: mon(r['price']) for b in s['basePlans'] if b['state'] == 'ACTIVE' for r in b['regionalConfigs']}
                  for s in m.subscriptions().list(packageName=p).execute()['subscriptions']]
        ref[p] = sorted((d for d in ref[p] if 'US' in d), key=lambda d: float(d['US'].split()[1]))
    print('地區數', len(want[0]), [len(x) for x in ref[src]], '來源缺', sorted(set(want[0]) - set(ref[src][0])), '多', sorted(set(ref[src][0]) - set(want[0])))
    for r in sorted(want[0]):
        a = ref[src][0].get(r, '-')
        if a.split()[0] != want[0][r].split()[0]:
            print('不同', r, '| 來源', a, ref[src][1].get(r), '| 換算', want[0][r], want[1][r],
                  '|', *[f"{p.split('.')[-1]} {ref[p][0].get(r)} {ref[p][-1].get(r)}" for p in list(ref)[1:]])

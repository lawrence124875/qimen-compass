#!/usr/bin/env python3
"""把一個 App 的 Play 訂閱（各國價格、試用優惠）原樣複製到另一個 App（play_subscriptions.yml mode=dump／copy）。

  SA=... SRC=tw.bcc.englishapp DST=com.lclab.chineseaudio MODE=dump|copy python3 tools/store/play_clone_subs.py
dump 只讀 SRC 並列出各國價格；copy 逐國照抄（不做匯率換算），商品文字取自 store/subs_<DST>.json（沒有就沿用 SRC），
已存在的商品不覆蓋。copy 完會再讀回 DST 和 SRC 逐國比對。
"""
import json, os, pathlib, sys
from google.oauth2 import service_account
from googleapiclient.discovery import build
from googleapiclient.errors import HttpError

SRC, DST, MODE = os.environ['SRC'], os.environ.get('DST', ''), os.environ.get('MODE', 'dump')
creds = service_account.Credentials.from_service_account_info(
    json.loads(os.environ['SA']), scopes=['https://www.googleapis.com/auth/androidpublisher'])
subs = build('androidpublisher', 'v3', credentials=creds, cache_discovery=False).monetization().subscriptions()
plans = subs.basePlans()
offers = plans.offers()
# 各國幣別依「地區版本」而定；從新到舊試，用第一個和來源幣別相符的
VERSIONS = ['2026/01', '2025/03', '2025/02', '2025/01', '2022/02', '2022/01']


def by_version(call):
    for i, v in enumerate(VERSIONS):
        try:
            r = call(v)
            VERSIONS[:] = [v]
            print('地區版本', v)
            return r
        except HttpError as e:
            print('地區版本', v, '不合：', str(e)[-160:])
            if e.resp.status != 400 or i == len(VERSIONS) - 1:
                raise


def money(p):
    return f"{p.get('currencyCode')} {int(p.get('units', 0)) + p.get('nanos', 0) / 1e9:g}"


def prices(pkg):
    out = {}
    for s in subs.list(packageName=pkg).execute().get('subscriptions', []):
        for b in s.get('basePlans', []):
            out[(s['productId'], b['basePlanId'])] = {
                r['regionCode']: (money(r['price']), r.get('newSubscriberAvailability', False)) for r in b.get('regionalConfigs', [])}
    return out


def dump(pkg):
    p = prices(pkg)
    keys = sorted(p)
    print('欄位：', keys)
    regions = sorted({r for v in p.values() for r in v})
    for r in regions:
        print(r, *[('%s%s' % (p[k][r][0], '' if p[k][r][1] else '(停售)')) if r in p[k] else '-' for k in keys], sep=' | ')
    print('地區數', len(regions))
    for s in subs.list(packageName=pkg).execute().get('subscriptions', []):
        print('文字', json.dumps([s['productId'], s.get('listings')], ensure_ascii=False))
        for b in s['basePlans']:
            print('方案', json.dumps({k: v for k, v in b.items() if k != 'regionalConfigs'}, ensure_ascii=False))
            for o in offers.list(packageName=pkg, productId=s['productId'], basePlanId=b['basePlanId']).execute().get('subscriptionOffers', []):
                o = dict(o); n = len(o.pop('regionalConfigs', []))
                for ph in o.get('phases', []):
                    ph['regionalConfigs'] = f"{len(ph.get('regionalConfigs', []))} 區"
                print('優惠', n, '區', json.dumps(o, ensure_ascii=False))


dump(SRC)
if MODE != 'copy':
    sys.exit(0)

tf = pathlib.Path(__file__).resolve().parents[2] / f'store/subs_{DST}.json'  # 可省略；沒有就沿用 SRC 的文字
texts = json.loads(tf.read_text(encoding='utf-8')) if tf.exists() else {}
have = {s['productId'] for s in subs.list(packageName=DST).execute().get('subscriptions', [])}
for s in subs.list(packageName=SRC).execute()['subscriptions']:
    pid = s['productId']
    active = [b for b in s['basePlans'] if b.get('state') == 'ACTIVE']
    if pid in have:
        print(pid, '已存在，不覆蓋')
    else:
        body = {'packageName': DST, 'productId': pid, 'listings': texts.get(pid) or s['listings'],
                'basePlans': [{k: v for k, v in b.items() if k != 'state'} for b in active]}
        if s.get('taxAndComplianceSettings'):
            body['taxAndComplianceSettings'] = s['taxAndComplianceSettings']
        by_version(lambda v: subs.create(packageName=DST, productId=pid, regionsVersion_version=v, body=body).execute())
        print(pid, '已建立')
    cur = subs.get(packageName=DST, productId=pid).execute()
    for b in cur['basePlans']:
        if b['state'] != 'ACTIVE':
            plans.activate(packageName=DST, productId=pid, basePlanId=b['basePlanId'], body={}).execute()
            print(pid, b['basePlanId'], '已啟用')
        got = {o['offerId']: o for o in offers.list(packageName=DST, productId=pid, basePlanId=b['basePlanId']).execute().get('subscriptionOffers', [])}
        for o in offers.list(packageName=SRC, productId=pid, basePlanId=b['basePlanId']).execute().get('subscriptionOffers', []):
            if o.get('state') != 'ACTIVE':
                continue
            oid = o['offerId']
            if oid not in got:
                nb = {k: v for k, v in o.items() if k != 'state'}
                nb['packageName'] = DST
                by_version(lambda v: offers.create(packageName=DST, productId=pid, basePlanId=b['basePlanId'], offerId=oid,
                                                   regionsVersion_version=v, body=nb).execute())
                got[oid] = {'state': 'DRAFT'}
            if got[oid].get('state') != 'ACTIVE':
                offers.activate(packageName=DST, productId=pid, basePlanId=b['basePlanId'], offerId=oid, body={}).execute()
            print(pid, oid, '優惠已啟用')

a, b = prices(SRC), prices(DST)
bad = [(k, r, v, b.get(k, {}).get(r)) for k in b for r, v in a[k].items() if b[k].get(r) != v]
print('比對：', {k: len(v) for k, v in b.items()}, '不一致', len(bad), bad[:10])
print(f'::notice title=訂閱::{DST} 建立完成，不一致 {len(bad)} 國')
sys.exit(1 if bad else 0)

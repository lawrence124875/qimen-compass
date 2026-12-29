#!/usr/bin/env python3
"""每日讀 Play Console 匯出到 Cloud Storage 的報表，整理五款 App 的安裝（各國）、訂單（月繳／年繳、各國）與 AdMob 廣告收入。
由 .github/workflows/play_stats.yml 呼叫。公開 repo：本程式不在日誌印出任何數字，結果只寫進 OUT 目錄，
再由 workflow 推到私人 repo。需 Secret PLAY_SERVICE_ACCOUNT_JSON（服務帳戶需有「查看財務資料」與下載報表權限）。
  SA=... BUCKET=pubsite_prod_xxx OUT=out python3 play_stats.py
"""
import csv, datetime as dt, io, json, os, sys, zipfile
from collections import Counter, defaultdict
from google.oauth2 import service_account
from googleapiclient.discovery import build

APPS = {
    'com.lclab.qiangua': '謙卦',
    'com.lclab.tarot': '光穗塔羅',
    'tw.bcc.englishapp': '智慧聽覺巡航',
    'com.lclab.qimen': '奇門羅盤',
    'com.lclab.chineseaudio': '中文聽覺巡航',  # 2026-12-30 加入；上架前沒有報表，顯示 0／無資料
}
BUCKET = os.environ['BUCKET']
OUT = os.environ.get('OUT', 'out')
TZ = dt.timezone(dt.timedelta(hours=8))
now = dt.datetime.now(TZ)
months = [now.strftime('%Y%m'), (now.replace(day=1) - dt.timedelta(days=1)).strftime('%Y%m')]

creds = service_account.Credentials.from_service_account_info(
    json.loads(os.environ['SA']), scopes=['https://www.googleapis.com/auth/devstorage.read_only'])
objs = build('storage', 'v1', credentials=creds, cache_discovery=False).objects()

def names(prefix):
    out, tok = [], None
    while True:
        r = objs.list(bucket=BUCKET, prefix=prefix, pageToken=tok, fields='items(name,updated),nextPageToken').execute()
        out += [(i['name'], i.get('updated', '')) for i in r.get('items', [])]
        tok = r.get('nextPageToken')
        if not tok:
            return out

def get(name):
    return objs.get_media(bucket=BUCKET, object=name).execute()

def text(b):
    for enc in ('utf-16', 'utf-8-sig'):
        try:
            t = b.decode(enc)
            if 'Date' in t[:200] or 'Order' in t[:200] or ',' in t[:200]:
                return t
        except UnicodeError:
            pass
    return b.decode('utf-8', 'replace')

def col(row, *keys):
    for k in keys:
        if k in row and row[k] not in (None, ''):
            return row[k]
    return ''

def num(x):
    try:
        return float(str(x).replace(',', ''))
    except ValueError:
        return 0.0

errors = []
inventory = []
for p in ('stats/', 'sales/', 'earnings/', 'financial-stats/'):
    try:
        inventory += [n for n, _ in names(p)]
    except Exception as e:  # noqa
        errors.append(f'list {p}: {type(e).__name__}')

# ---------- 安裝（各國） ----------
import re
all_months = sorted({x for n in inventory for x in re.findall(r'_(\d{6})(?:_|\.)', n)})
installs = {}
for pkg, label in APPS.items():
    by_day = defaultdict(Counter)   # date -> country -> 每日使用者安裝
    active = defaultdict(float)     # date -> 有效裝置
    for m in all_months:
        name = f'stats/installs/installs_{pkg}_{m}_country.csv'
        if name not in inventory:
            continue
        try:
            for row in csv.DictReader(io.StringIO(text(get(name)))):
                d = col(row, 'Date')
                c = col(row, 'Country') or '??'
                n = num(col(row, 'Daily User Installs', 'Daily Device Installs', 'Install events'))
                by_day[d][c] += n
                active[d] += num(col(row, 'Active Device Installs'))
        except Exception as e:  # noqa
            errors.append(f'installs {pkg} {m}: {type(e).__name__}')
    days = sorted(by_day)
    latest = days[-1] if days else None
    prev = days[-2] if len(days) > 1 else None
    mtd = Counter()
    for d in days:
        if d[:7].replace('-', '') == months[0]:
            mtd.update(by_day[d])
    installs[pkg] = {
        'app': label, 'latest_date': latest,
        'latest_total': int(sum(by_day[latest].values())) if latest else 0,
        'latest_by_country': {k: int(v) for k, v in by_day[latest].most_common() if v} if latest else {},
        'prev_date': prev, 'prev_total': int(sum(by_day[prev].values())) if prev else 0,
        'month_total': int(sum(mtd.values())),
        'month_by_country': {k: int(v) for k, v in mtd.most_common() if v},
        'all_total': int(sum(sum(c.values()) for c in by_day.values())),
        'all_by_country': {k: int(v) for k, v in sum(by_day.values(), Counter()).most_common() if v},
        'active_devices': int(active[latest]) if latest else 0,
    }

# ---------- 訂單（月繳／年繳、各國） ----------
def plan_of(sku, base):
    t = f'{sku} {base}'.lower()
    if any(k in t for k in ('year', 'annual', 'yearly', '12m', 'p1y')):
        return '年繳'
    if any(k in t for k in ('month', 'p1m')):
        return '月繳'
    return '其他'

orders = {pkg: [] for pkg in APPS}
for m in all_months:
    name = f'sales/salesreport_{m}.zip'
    if name not in inventory:
        continue
    try:
        z = zipfile.ZipFile(io.BytesIO(get(name)))
        for member in z.namelist():
            rdr = csv.DictReader(io.StringIO(text(z.read(member))))
            for row in rdr:
                pkg = col(row, 'Package ID', 'Product ID', 'Package Name')
                if pkg not in orders:
                    continue
                orders[pkg].append({
                    'date': col(row, 'Order Charged Date', 'Transaction Date'),
                    'status': col(row, 'Financial Status', 'Transaction Type'),
                    'plan': plan_of(col(row, 'SKU ID', 'Product id'), col(row, 'Base Plan or Purchase Option ID', 'Base Plan ID')),
                    'sku': col(row, 'SKU ID', 'Product id'),
                    'country': col(row, 'Country of Buyer', 'Buyer Country') or '??',
                    'currency': col(row, 'Currency of Sale', 'Buyer Currency'),
                    'amount': num(col(row, 'Charged Amount', 'Amount (Buyer Currency)')),
                })
    except Exception as e:  # noqa
        errors.append(f'sales {m}: {type(e).__name__}')

# ---------- 訂閱統計（各方案、各國：新訂閱／取消／有效） ----------
subs = {}
for pkg in APPS:
    per = {}
    for n in inventory:
        if not (n.startswith(f'financial-stats/subscriptions/subscriptions_{pkg}_') and n.endswith('_country.csv')):
            continue
        sku_m = n[len(f'financial-stats/subscriptions/subscriptions_{pkg}_'):-len('_country.csv')]
        sku, m = sku_m.rsplit('_', 1)
        try:
            for row in csv.DictReader(io.StringIO(text(get(n)))):
                d = col(row, 'Date')
                c = col(row, 'Country') or '??'
                e = per.setdefault(plan_of(sku, ''), {'by_day': defaultdict(Counter), 'cancel': defaultdict(Counter), 'active': defaultdict(Counter)})
                e['by_day'][d][c] += num(col(row, 'New Subscriptions'))
                e['cancel'][d][c] += num(col(row, 'Cancelled Subscriptions'))
                e['active'][d][c] += num(col(row, 'Active Subscriptions'))
        except Exception as ex:  # noqa
            errors.append(f'subs {pkg} {sku} {m}: {type(ex).__name__}')
    out = {}
    for plan, e in per.items():
        days = sorted(e['by_day'])
        latest = days[-1] if days else None
        mtd, mc = Counter(), Counter()
        for d in days:
            if d[:7].replace('-', '') == months[0]:
                mtd.update(e['by_day'][d]); mc.update(e['cancel'][d])
        out[plan] = {'latest_date': latest,
                     'latest_new': {k: int(v) for k, v in e['by_day'][latest].most_common() if v} if latest else {},
                     'month_new': {k: int(v) for k, v in mtd.most_common() if v},
                     'month_cancel': int(sum(mc.values())),
                     'all_new': {k: int(v) for k, v in sum(e['by_day'].values(), Counter()).most_common() if v},
                     'all_cancel': int(sum(sum(c.values()) for c in e['cancel'].values())),
                     'active': {k: int(v) for k, v in e['active'][latest].most_common() if v} if latest else {}}
    subs[pkg] = out

sales = {}
for pkg, rows in orders.items():
    charged = [r for r in rows if r['status'].lower() in ('charged', 'chargeable', '')]
    refunds = [r for r in rows if 'refund' in r['status'].lower()]
    dates = sorted({r['date'] for r in charged if r['date']})
    latest = dates[-1] if dates else None

    def summarize(rs):
        s = defaultdict(Counter)
        for r in rs:
            s[r['plan']][r['country']] += 1
        return {p: dict(c.most_common()) for p, c in s.items()}

    month_rows = [r for r in charged if r['date'][:7].replace('-', '') == months[0]]
    tot_rev = defaultdict(float)
    for r in charged:
        tot_rev[r['currency']] += r['amount']
    rev = defaultdict(float)
    for r in month_rows:
        rev[r['currency']] += r['amount']
    sales[pkg] = {
        'app': APPS[pkg], 'latest_date': latest,
        'latest': summarize([r for r in charged if r['date'] == latest]) if latest else {},
        'month': summarize(month_rows),
        'month_orders': len(month_rows),
        'month_refunds': len([r for r in refunds if r['date'][:7].replace('-', '') == months[0]]),
        'month_revenue_by_currency': {k: round(v, 2) for k, v in rev.items()},
        'all': summarize(charged), 'all_orders': len(charged), 'all_refunds': len(refunds),
        'all_revenue_by_currency': {k: round(v, 2) for k, v in tot_rev.items()},
    }


# ---------- AdMob 廣告收入（OAuth：ADMOB_CLIENT_ID／ADMOB_CLIENT_SECRET／ADMOB_REFRESH_TOKEN） ----------
admob = {}
if os.environ.get('ADMOB_REFRESH_TOKEN'):
    try:
        from google.oauth2.credentials import Credentials
        ac = Credentials(None, refresh_token=os.environ['ADMOB_REFRESH_TOKEN'],
                         client_id=os.environ['ADMOB_CLIENT_ID'], client_secret=os.environ['ADMOB_CLIENT_SECRET'],
                         token_uri='https://oauth2.googleapis.com/token',
                         scopes=['https://www.googleapis.com/auth/admob.readonly'])
        api = build('admob', 'v1', credentials=ac, cache_discovery=False)
        acct = api.accounts().list().execute()['account'][0]['name']
        today = now.date()
        first = today.replace(day=1)
        last_end = first - dt.timedelta(days=1)
        periods = {'today': (today, today), 'yesterday': (today - dt.timedelta(days=1),) * 2,
                   'month': (first, today), 'last_month': (last_end.replace(day=1), last_end),
                   'all': (dt.date(2020, 1, 1), today)}
        def ymd(d):
            return {'year': d.year, 'month': d.month, 'day': d.day}
        for key, (a, b) in periods.items():
            rows = api.accounts().networkReport().generate(parent=acct, body={'reportSpec': {
                'dateRange': {'startDate': ymd(a), 'endDate': ymd(b)},
                'dimensions': ['APP'], 'metrics': ['ESTIMATED_EARNINGS', 'IMPRESSIONS'],
                'localizationSettings': {'currencyCode': 'USD'}}}).execute()
            per = {}
            for r in rows:
                if 'row' not in r:
                    continue
                app = r['row']['dimensionValues']['APP'].get('displayLabel') or r['row']['dimensionValues']['APP'].get('value')
                m = r['row']['metricValues']
                per[app] = {'usd': round(int(m.get('ESTIMATED_EARNINGS', {}).get('microsValue', 0)) / 1e6, 2),
                            'impressions': int(m.get('IMPRESSIONS', {}).get('integerValue', 0))}
            admob[key] = {'from': a.isoformat(), 'to': b.isoformat(), 'apps': per,
                          'total_usd': round(sum(v['usd'] for v in per.values()), 2)}
    except Exception as e:
        errors.append(f'admob: {type(e).__name__}')


data = {'months_covered': [all_months[0], all_months[-1]] if all_months else [], 'generated_taipei': now.strftime('%Y-%m-%d %H:%M'), 'month': months[0],
        'installs': installs, 'sales': sales, 'subscriptions': subs, 'admob': admob, 'errors': errors,
        'inventory': sorted(n for n in inventory if any(p in n for p in APPS) or n.startswith(('sales/', 'earnings/')))}

def fmt(d):
    return '、'.join(f'{k} {v}' for k, v in d.items()) or '無'

lines = [f'# 五款 App 每日數據（{data["generated_taipei"]} 台北）', '',
         'Play 報表每天更新一次，通常落後 1–2 天；免費試用開始不算訂單，試用轉付費時才出現。累計＝Play 匯出報表裡最早月份（' + (all_months[0] if all_months else '無') + '）至今。', '']
for pkg in APPS:
    i, s = installs[pkg], sales[pkg]
    lines += [f'## {i["app"]}',
              f'- 安裝（{i["latest_date"] or "無資料"}）：{i["latest_total"]}（前一天 {i["prev_total"]}）｜各國：{fmt(i["latest_by_country"])}',
              f'- 本月安裝：{i["month_total"]}｜各國：{fmt(i["month_by_country"])}｜有效裝置 {i["active_devices"]}',
              f'- 訂單（{s["latest_date"] or "本月尚無"}）：' + ('；'.join(f'{p} {fmt(c)}' for p, c in s['latest'].items()) or '無'),
              f'- 本月訂單 {s["month_orders"]} 筆（退款 {s["month_refunds"]}）：' + ('；'.join(f'{p} {fmt(c)}' for p, c in s['month'].items()) or '無')
              + (f'｜金額 {fmt(s["month_revenue_by_currency"])}' if s['month_revenue_by_currency'] else ''),
              f'- 累計安裝：{i["all_total"]}｜各國：{fmt(i["all_by_country"])}',
              f'- 累計訂單 {s["all_orders"]} 筆（退款 {s["all_refunds"]}）：' + ('；'.join(f'{p} {fmt(c)}' for p, c in s['all'].items()) or '無')
              + (f'｜金額 {fmt(s["all_revenue_by_currency"])}' if s['all_revenue_by_currency'] else ''),
              ]
    for plan, e in subs[pkg].items():
        lines.append(f'- 訂閱{plan}：新訂閱（{e["latest_date"]}）{fmt(e["latest_new"])}｜本月新訂閱 {fmt(e["month_new"])}｜本月取消 {e["month_cancel"]}｜累計新訂閱 {fmt(e["all_new"])}｜累計取消 {e["all_cancel"]}｜有效 {fmt(e["active"])}')
    lines.append('')
if admob:
    names_ = {'today': '今天', 'yesterday': '昨天', 'month': '本月', 'last_month': '上月', 'all': '累計'}
    lines += ['## 廣告收入（AdMob 預估，美元）',
              '- ' + '｜'.join(f'{names_[k]} US${v["total_usd"]}' for k, v in admob.items())]
    apps_ = sorted({a for v in admob.values() for a in v['apps']})
    for a in apps_:
        lines.append(f'- {a}：' + '｜'.join(f'{names_[k]} US${v["apps"].get(a, {}).get("usd", 0)}' for k, v in admob.items()))
    lines.append('')
if errors:
    lines += ['## 讀取錯誤', *[f'- {e}' for e in errors]]

os.makedirs(OUT, exist_ok=True)
with open(f'{OUT}/latest.json', 'w', encoding='utf-8') as f:
    json.dump(data, f, ensure_ascii=False, indent=1)
with open(f'{OUT}/latest.md', 'w', encoding='utf-8') as f:
    f.write('\n'.join(lines) + '\n')
# 日誌只印狀態，不印數字
print(f'檔案 {len(inventory)} 個；錯誤 {len(errors)} 個')
for e in errors:
    print('::warning::' + e)
sys.exit(1 if inventory == [] else 0)

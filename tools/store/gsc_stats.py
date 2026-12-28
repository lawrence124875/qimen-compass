#!/usr/bin/env python3
"""每週讀 Search Console（網站 lawrence124875.github.io）：近 7 天曝光、點擊（和前 7 天比）、熱門查詢與頁面，
以及 sitemap 每個網址的收錄狀態（URL Inspection API）。由 .github/workflows/ga4_stats.yml 呼叫。
公開 repo：日誌不印任何數字或帳號，結果只寫進 OUT/gsc.json，再推到私人 repo qimen-content 的 play-stats 分支（gsc/）。
需 Secret PLAY_SERVICE_ACCOUNT_JSON；該服務帳戶要在 Search Console 被加為使用者（受限即可），
其 GCP 專案要啟用 Google Search Console API。沒權限時也會寫出錯誤與服務帳戶信箱。
"""
import concurrent.futures as cf, datetime as dt, json, os, time, urllib.parse, urllib.request, xml.etree.ElementTree as ET
from google.oauth2 import service_account
from google.auth.transport.requests import AuthorizedSession

SITE_HOST = 'lawrence124875.github.io'
OUT = os.environ.get('OUT', 'out')
os.makedirs(OUT, exist_ok=True)
TZ = dt.timezone(dt.timedelta(hours=8))
info = json.loads(os.environ['SA'])
creds = service_account.Credentials.from_service_account_info(
    info, scopes=['https://www.googleapis.com/auth/webmasters.readonly'])
s = AuthorizedSession(creds)
res = {'generated_taipei': dt.datetime.now(TZ).strftime('%Y-%m-%d %H:%M'),
       'service_account': info.get('client_email', ''), 'site': None, 'errors': []}

def err(where, r):
    try:
        m = r.json().get('error', {}).get('message', '')
    except ValueError:
        m = r.text[:300]
    res['errors'].append({'where': where, 'status': r.status_code, 'message': m[:500]})

API = 'https://searchconsole.googleapis.com'
r = s.get(f'{API}/webmasters/v3/sites', timeout=30)
sites = [x['siteUrl'] for x in r.json().get('siteEntry', [])] if r.ok else []
if not r.ok:
    err('sites', r)
site = next((x for x in sites if SITE_HOST in x), None)
res['site'] = site

def save():
    json.dump(res, open(os.path.join(OUT, 'gsc.json'), 'w'), ensure_ascii=False, indent=1)

if not site:
    if r.ok:
        res['errors'].append({'where': 'sites', 'status': 0, 'message': 'service account has no access to the site'})
    save(); print('done'); raise SystemExit(0)

enc = urllib.parse.quote(site, safe='')
end = dt.date.today() - dt.timedelta(days=3)  # Search Console 約落後 2–3 天
cur = (end - dt.timedelta(days=6), end)
prev = (cur[0] - dt.timedelta(days=7), cur[0] - dt.timedelta(days=1))
res['periods'] = {'d7': [str(cur[0]), str(cur[1])], 'prev7': [str(prev[0]), str(prev[1])]}

def query(rng, dims, limit=25):
    body = {'startDate': str(rng[0]), 'endDate': str(rng[1]), 'dimensions': dims, 'rowLimit': limit}
    rr = s.post(f'{API}/webmasters/v3/sites/{enc}/searchAnalytics/query', json=body, timeout=60)
    if not rr.ok:
        err(f'query {dims}', rr); return []
    return [{'keys': x.get('keys', []), 'clicks': x['clicks'], 'impressions': x['impressions'],
             'position': round(x['position'], 1)} for x in rr.json().get('rows', [])]

res['totals'] = {'d7': query(cur, []), 'prev7': query(prev, [])}
res['top_queries'] = query(cur, ['query'])
res['top_pages'] = query(cur, ['page'])
res['by_country'] = query(cur, ['country'], 15)

rr = s.get(f'{API}/webmasters/v3/sites/{enc}/sitemaps', timeout=30)
res['sitemaps'] = rr.json().get('sitemap', []) if rr.ok else []
if not rr.ok:
    err('sitemaps', rr)

# 從網站的 sitemap（可能是 sitemap index）收集所有網址，逐一檢查收錄狀態
def fetch(u):
    with urllib.request.urlopen(u, timeout=30) as f:
        return f.read()
ns = '{http://www.sitemaps.org/schemas/sitemap/0.9}'
urls, todo, seen = [], [f'https://{SITE_HOST}/sitemap.xml'], set()
while todo:
    u = todo.pop()
    if u in seen:
        continue
    seen.add(u)
    try:
        root = ET.fromstring(fetch(u))
    except Exception as e:  # noqa
        res['errors'].append({'where': f'sitemap {u}', 'status': 0, 'message': str(e)[:200]}); continue
    if root.tag.endswith('sitemapindex'):
        todo += [x.text.strip() for x in root.iter(ns + 'loc')]
    else:
        urls += [x.text.strip() for x in root.iter(ns + 'loc')]
urls = sorted(set(urls))
states, indexed_by_lang, fails = {}, {}, []
deadline = time.time() + 20 * 60  # 最多 20 分鐘，週報 06:17 前一定寫得出檔案

def inspect(u):
    if time.time() > deadline:
        return u, None, 'skipped'
    for attempt in range(3):
        try:
            rr = s.post(f'{API}/v1/urlInspection/index:inspect', json={'inspectionUrl': u, 'siteUrl': site}, timeout=30)
        except Exception as e:  # noqa
            last = str(e)[:200]; time.sleep(2); continue
        if rr.status_code == 429:
            time.sleep(10 * (attempt + 1)); last = '429'; continue
        if not rr.ok:
            return u, None, rr
        return u, rr.json().get('inspectionResult', {}).get('indexStatusResult', {}), None
    return u, None, last

with cf.ThreadPoolExecutor(max_workers=8) as ex:
    for u, ir, e in ex.map(inspect, urls[:1500]):
        if ir is None:
            fails.append(e)
            continue
        st = ir.get('coverageState', 'unknown')
        states[st] = states.get(st, 0) + 1
        if ir.get('verdict') == 'PASS':
            seg = urllib.parse.urlparse(u).path.strip('/').split('/')[0] or '(root)'
            indexed_by_lang[seg] = indexed_by_lang.get(seg, 0) + 1
for e in [f for f in fails if not isinstance(f, str)][:3]:
    err('inspect', e)
skipped = sum(1 for f in fails if f == 'skipped')
if any(isinstance(f, str) and f != 'skipped' for f in fails):
    res['errors'].append({'where': 'inspect', 'status': 0, 'message': next(f for f in fails if isinstance(f, str) and f != 'skipped')})
res['index'] = {'sitemap_urls': len(urls), 'inspected': sum(states.values()), 'skipped_for_time': skipped,
                'indexed': sum(indexed_by_lang.values()), 'by_state': states, 'indexed_by_section': indexed_by_lang}
save()
print('done')

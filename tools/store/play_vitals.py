#!/usr/bin/env python3
"""讀 Google Play Android vitals（Play Developer Reporting API）：五款 App 近 7 天的崩潰率、ANR（當機無回應）率、
錯誤問題清單，接在 play_stats.py 產生的 OUT/latest.md 後面（並寫進 latest.json 的 vitals）。
預設只在早上（台北 12 點前）的那次加進報告，因為 vitals 一天只更新一次；VITALS=true 時一律加。
公開 repo：日誌只印每款「讀到／讀不到」，不印任何數字或錯誤明細。
需 Secret PLAY_SERVICE_ACCOUNT_JSON（服務帳戶要能看 App 資訊），且 GCP 專案已啟用 Google Play Developer Reporting API。
  SA=... OUT=out python3 play_vitals.py
"""
import datetime as dt, json, os, sys, urllib.parse
from google.oauth2 import service_account
from google_auth_httplib2 import AuthorizedHttp

APPS = {
    'com.lclab.qiangua': '謙卦',
    'com.lclab.tarot': '光穗塔羅',
    'tw.bcc.englishapp': '智慧聽覺巡航',
    'com.lclab.qimen': '奇門羅盤',
    'com.lclab.chineseaudio': '中文聽覺巡航',
}
BASE = 'https://playdeveloperreporting.googleapis.com/v1beta1/apps/'
# Play 的「不良行為門檻」：使用者感知崩潰率 1.09%、使用者感知 ANR 率 0.47%
CRASH_BAD, ANR_BAD = 0.0109, 0.0047
OUT = os.environ.get('OUT', 'out')
TZ = dt.timezone(dt.timedelta(hours=8))
now = dt.datetime.now(TZ)

if now.hour >= 12 and os.environ.get('VITALS', '').lower() != 'true':
    print('下午那次不加 vitals（資料一天更新一次）')
    sys.exit(0)

creds = service_account.Credentials.from_service_account_info(
    json.loads(os.environ['SA']), scopes=['https://www.googleapis.com/auth/playdeveloperreporting'])
http = AuthorizedHttp(creds)

class ApiError(Exception):
    def __init__(self, status, msg):
        super().__init__(status); self.status, self.msg = status, msg

def call(method, url, body=None):
    resp, content = http.request(url, method=method, body=json.dumps(body) if body else None,
                                 headers={'Content-Type': 'application/json'})
    data = json.loads(content or b'{}')
    if int(resp.status) >= 400:
        raise ApiError(int(resp.status), (data.get('error') or {}).get('message', ''))
    return data

def ymd(d):
    return {'year': d.year, 'month': d.month, 'day': d.day}

RAW = {}  # 原始回應只寫進私人 repo 的 latest.json（除錯用）

def metric_set(pkg, name, metrics):
    info = call('GET', f'{BASE}{pkg}/{name}')
    RAW.setdefault(pkg, {})[name + '_info'] = info
    fresh = [f for f in info.get('freshnessInfo', {}).get('freshnesses', []) if f.get('aggregationPeriod') == 'DAILY']
    if not fresh:
        return None, None
    e = fresh[0]['latestEndTime']
    end = dt.date(e['year'], e['month'], e['day'])
    start = end - dt.timedelta(days=7)
    tz = {'id': 'America/Los_Angeles'}
    body = {'timelineSpec': {'aggregationPeriod': 'DAILY', 'startTime': {**ymd(start), 'timeZone': tz},
                             'endTime': {**ymd(end), 'timeZone': tz}}, 'metrics': metrics}
    resp = call('POST', f'{BASE}{pkg}/{name}:query', body)
    RAW.setdefault(pkg, {})[name] = resp
    rows = resp.get('rows', [])
    # 7 天平均（以使用者數加權）
    tot_u, acc = 0.0, {}
    for r in rows:
        vals = {m['metric']: float(m.get('decimalValue', {}).get('value', 'nan')) for m in r.get('metrics', []) if 'decimalValue' in m}
        u = vals.get('distinctUsers', 0.0)
        if u != u:  # nan
            continue
        tot_u += u
        for k, v in vals.items():
            if k != 'distinctUsers' and v == v:
                acc[k] = acc.get(k, 0.0) + v * u
    last_day = end - dt.timedelta(days=1)
    if tot_u <= 0:
        return {'users': 0}, last_day
    return {'users': int(tot_u), **{k: v / tot_u for k, v in acc.items()}}, last_day

def issues(pkg):
    q = urllib.parse.urlencode({'pageSize': 20})
    out = []
    resp = call('GET', f'{BASE}{pkg}/errorIssues:search?{q}')
    RAW.setdefault(pkg, {})['errorIssues'] = resp
    for it in resp.get('errorIssues', []):
        out.append({'type': it.get('type', ''), 'cause': it.get('cause', '') or it.get('location', ''),
                    'reports': int(it.get('errorReportCount', 0) or 0), 'users': int(it.get('distinctUsers', 0) or 0),
                    'last_version': (it.get('lastAppVersion') or {}).get('versionCode', ''),
                    'first_version': (it.get('firstAppVersion') or {}).get('versionCode', ''),
                    'last_seen': (it.get('lastErrorReportTime') or '')[:10]})
    out.sort(key=lambda x: x['last_seen'], reverse=True)
    return out

def pct(x):
    return f'{x * 100:.2f}%'

vitals, lines, status = {}, ['## 程式健康（Google Play Android vitals，近 7 天）'], []
recent = (now - dt.timedelta(days=7)).strftime('%Y-%m-%d')
for pkg, app in APPS.items():
    v = {'app': app}
    try:
        crash, day = metric_set(pkg, 'crashRateMetricSet', ['crashRate', 'userPerceivedCrashRate', 'distinctUsers'])
        anr, day2 = metric_set(pkg, 'anrRateMetricSet', ['anrRate', 'userPerceivedAnrRate', 'distinctUsers'])
        iss = issues(pkg)
        v.update(crash=crash, anr=anr, issues=iss, data_date=str(day or day2 or ''))
        status.append(f'{app}: 讀到')
    except ApiError as e:
        v['error'] = f'HTTP {e.status}'
        v['error_msg'] = e.msg[:200]
        status.append(f'{app}: 讀不到 HTTP {e.status}')
    except Exception as e:
        v['error'] = type(e).__name__
        status.append(f'{app}: 讀不到 {type(e).__name__}')
    vitals[pkg] = v

    if 'error' in v:
        hint = '（API 未啟用或沒權限）' if v['error'] in ('HTTP 403', 'HTTP 401') else ('（Play 還沒有這款的資料）' if v['error'] == 'HTTP 404' else '')
        lines.append(f'- {app}：讀不到 {v["error"]}{hint}')
        continue
    crash, anr, iss = v['crash'], v['anr'], v['issues']
    new_iss = [i for i in iss if i['last_seen'] >= recent]
    no_c = not crash or not crash.get('users') or 'userPerceivedCrashRate' not in crash
    no_a = not anr or not anr.get('users') or 'userPerceivedAnrRate' not in anr
    parts = []
    if not no_c:
        parts.append(f'崩潰 {pct(crash["userPerceivedCrashRate"])}' + ('⚠️超過 Play 門檻' if crash['userPerceivedCrashRate'] > CRASH_BAD else ''))
    if not no_a:
        parts.append(f'ANR {pct(anr["userPerceivedAnrRate"])}' + ('⚠️超過 Play 門檻' if anr['userPerceivedAnrRate'] > ANR_BAD else ''))
    if no_c and no_a:
        rate = '崩潰率、ANR 率資料不足（使用者太少，Play 沒給數字）'
    else:
        rate = '、'.join(parts + (['崩潰率資料不足'] if no_c else []) + (['ANR 資料不足'] if no_a else []))
    users = max((crash or {}).get('users', 0), (anr or {}).get('users', 0))
    head = f'- {app}（資料到 {v["data_date"] or "無"}' + (f'，使用者 {users}' if users else '') + f'）：{rate}'
    if new_iss:
        top = '；'.join(f'{"崩潰" if i["type"] == "CRASH" else "ANR" if i["type"] == "APPLICATION_NOT_RESPONDING" else i["type"]} '
                       f'{i["cause"][:60]}（版本 {i["last_version"] or "?"}，{i["users"]} 人／{i["reports"]} 次，最近 {i["last_seen"]}）'
                       for i in new_iss[:3])
        more = f'；另 {len(new_iss) - 3} 個' if len(new_iss) > 3 else ''
        lines.append(f'{head}｜近 7 天有問題 {len(new_iss)} 個：{top}{more}')
    elif iss:
        lines.append(f'{head}｜近 7 天沒有新的錯誤（較早的 {len(iss)} 個沒再出現）')
    else:
        lines.append(f'{head}｜沒有錯誤紀錄')
lines.append('')

with open(f'{OUT}/latest.md', 'a', encoding='utf-8') as f:
    f.write('\n'.join(lines) + '\n')
try:
    p = f'{OUT}/latest.json'
    d = json.load(open(p, encoding='utf-8'))
    d['vitals'] = vitals
    d['vitals_raw'] = RAW
    json.dump(d, open(p, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
except Exception as e:
    print(f'::warning::latest.json 沒寫入 vitals：{type(e).__name__}')
for s in status:
    print(s)

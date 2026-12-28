#!/usr/bin/env python3
"""每週讀 GA4（網站 LC Lab 與四款 App 共用的 Firebase 屬性），給每週 App 週報用。
由 .github/workflows/ga4_stats.yml 呼叫。公開 repo：本程式不在日誌印出任何數字或帳號，結果只寫進 OUT 目錄，
再由 workflow 推到私人 repo qimen-content 的 play-stats 分支（ga4/）。
需 Secret PLAY_SERVICE_ACCOUNT_JSON；該服務帳戶要在 GA4 被加為「檢視者」，且其 GCP 專案要啟用
Google Analytics Admin API 與 Google Analytics Data API。尚未授權時也會寫出 ga4/latest.json，記錄服務帳戶信箱與錯誤，方便設定。
  SA=... OUT=out python3 ga4_stats.py
"""
import datetime as dt, json, os
from google.oauth2 import service_account
from google.auth.transport.requests import AuthorizedSession

OUT = os.environ.get('OUT', 'out')
os.makedirs(OUT, exist_ok=True)
TZ = dt.timezone(dt.timedelta(hours=8))
info = json.loads(os.environ['SA'])
creds = service_account.Credentials.from_service_account_info(
    info, scopes=['https://www.googleapis.com/auth/analytics.readonly'])
s = AuthorizedSession(creds)
res = {'generated_taipei': dt.datetime.now(TZ).strftime('%Y-%m-%d %H:%M'),
       'service_account': info.get('client_email', ''), 'gcp_project': info.get('project_id', ''),
       'properties': [], 'errors': []}

def err(where, r):
    try:
        m = r.json().get('error', {}).get('message', '')
    except ValueError:
        m = r.text[:300]
    res['errors'].append({'where': where, 'status': r.status_code, 'message': m[:500]})

r = s.get('https://analyticsadmin.googleapis.com/v1beta/accountSummaries?pageSize=200')
props = []
if r.ok:
    for a in r.json().get('accountSummaries', []):
        for p in a.get('propertySummaries', []):
            props.append({'account': a.get('displayName', ''), 'property': p['property'],
                          'name': p.get('displayName', '')})
else:
    err('accountSummaries', r)

RANGES = [{'startDate': '7daysAgo', 'endDate': 'yesterday', 'name': 'd7'},
          {'startDate': '28daysAgo', 'endDate': 'yesterday', 'name': 'd28'}]

def ev(name):
    return {'filter': {'fieldName': 'eventName', 'stringFilter': {'value': name}}}

QUERIES = {
    # 網站：Play 下載連結點擊（自訂參數 app／lang 要先在 GA4 註冊成自訂維度；沒註冊就用備援）
    'play_click_by_app_lang': {'dimensions': ['customEvent:app', 'customEvent:lang'], 'filter': ev('play_click')},
    'play_click_by_page': {'dimensions': ['pagePath'], 'filter': ev('play_click')},
    'outbound_play_links': {'dimensions': ['linkUrl'], 'filter': {'filter': {
        'fieldName': 'linkUrl', 'stringFilter': {'matchType': 'CONTAINS', 'value': 'play.google.com'}}}},
    'play_click_by_app_lang_source': {'dimensions': ['customEvent:app', 'customEvent:lang', 'sessionSource'],
                                      'filter': ev('play_click')},
    # 網站：總瀏覽、使用者、工作階段，以及流量來源
    'site_totals': {'dimensions': [], 'metrics': ['screenPageViews', 'activeUsers', 'sessions']},
    'site_by_source': {'dimensions': ['sessionSource', 'sessionMedium'], 'metrics': ['sessions', 'activeUsers', 'screenPageViews']},
    # App：首次開啟的來源（Play 安裝參照 utm_source=website 會記在 first_open 的首次來源）
    'first_open_by_source': {'dimensions': ['streamName', 'firstUserSource', 'firstUserMedium', 'firstUserCampaignName'],
                             'filter': ev('first_open')},
}

for p in props:
    out = dict(p, reports={})
    for key, q in QUERIES.items():
        mets = q.get('metrics', ['eventCount'])
        body = {'dateRanges': RANGES, 'dimensions': [{'name': d} for d in q['dimensions']],
                'metrics': [{'name': m} for m in mets], 'limit': 1000}
        if q.get('filter'):
            body['dimensionFilter'] = q['filter']
        rr = s.post(f"https://analyticsdata.googleapis.com/v1beta/{p['property']}:runReport", json=body)
        if not rr.ok:
            err(f"{p['property']} {key}", rr)
            continue
        rows = []
        for row in rr.json().get('rows', []):
            dims = [d.get('value', '') for d in row.get('dimensionValues', [])]
            # 有兩個日期區間時，GA4 會在最後多一欄 dateRange
            vals = [float(m.get('value', 0)) for m in row.get('metricValues', [])]
            rows.append({'dims': dims, 'count': int(vals[0]) if vals else 0, 'metrics': dict(zip(mets, vals))})
        out['reports'][key] = {'dimensions': q['dimensions'] + ['dateRange'], 'metrics': mets, 'rows': rows}
    res['properties'].append(out)

json.dump(res, open(os.path.join(OUT, 'ga4.json'), 'w'), ensure_ascii=False, indent=1)
print('done')

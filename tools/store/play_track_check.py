# 唯讀：列出英文 App 各軌道版本，並試讀 Android vitals 錯誤（Reporting API）。
import json, os
from google.oauth2 import service_account
from googleapiclient.discovery import build
PKG = 'tw.bcc.englishapp'
info = json.loads(os.environ['SA'])
c = service_account.Credentials.from_service_account_info(info, scopes=['https://www.googleapis.com/auth/androidpublisher'])
ap = build('androidpublisher', 'v3', credentials=c, cache_discovery=False)
e = ap.edits().insert(packageName=PKG, body={}).execute()
try:
    for t in ap.edits().tracks().list(packageName=PKG, editId=e['id']).execute().get('tracks', []):
        for r in t.get('releases', []):
            print('TRACK', t['track'], r.get('status'), r.get('versionCodes'), r.get('name'), r.get('userFraction', ''))
finally:
    ap.edits().delete(packageName=PKG, editId=e['id']).execute()
try:
    rc = service_account.Credentials.from_service_account_info(info, scopes=['https://www.googleapis.com/auth/playdeveloperreporting'])
    rp = build('playdeveloperreporting', 'v1beta1', credentials=rc, cache_discovery=False)
    res = rp.vitals().errors().issues().search(parent=f'apps/{PKG}', pageSize=20, interval_startTime_year=2026, interval_startTime_month=12, interval_startTime_day=25).execute() if False else rp.vitals().errors().issues().search(parent=f'apps/{PKG}', pageSize=20).execute()
    for i in res.get('errorIssues', []):
        print('ISSUE', i.get('type'), i.get('cause', '')[:120], '|', i.get('location', '')[:80], '| events', i.get('errorReportCount'), 'users', i.get('distinctUsers'), '| ver', i.get('lastAppVersion', {}).get('versionCode'), i.get('firstAppVersion', {}).get('versionCode'), '| last', i.get('lastErrorReportTime', '')[:10])
    print('ISSUES_DONE', len(res.get('errorIssues', [])))
except Exception as ex:
    print('REPORTING_FAIL', str(ex)[:300])

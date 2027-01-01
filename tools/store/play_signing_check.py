#!/usr/bin/env python3
"""唯讀：Play 產生的 APK 用哪張憑證簽（＝Play App Signing 是否啟用）、各軌目前版本。"""
import json, os
from google.oauth2 import service_account
from google.auth.transport.requests import AuthorizedSession
s = AuthorizedSession(service_account.Credentials.from_service_account_info(
    json.loads(os.environ['SA']), scopes=['https://www.googleapis.com/auth/androidpublisher']))
pkg = os.environ['PKG']; base = f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{pkg}'
out = []
for vc in os.environ['VCS'].split(','):
    r = s.get(f'{base}/generatedApks/{vc}', timeout=60)
    g = r.json().get('generatedApks', []) if r.ok else []
    out.append(f"版本 {vc}：" + (', '.join(sorted({x.get('certificateSha256Hash', '?') for x in g})) or f'HTTP {r.status_code}'))
print('::notice title=Play 簽章::' + '%0A'.join(out))
e = s.post(f'{base}/edits', json={}, timeout=60).json()['id']
t = s.get(f'{base}/edits/{e}/tracks/alpha', timeout=60).json()
s.delete(f'{base}/edits/{e}', timeout=60)
msg = []
for r in t.get('releases', []):
    n = {x['language']: x['text'] for x in r.get('releaseNotes', [])}
    msg.append(f"{r.get('name')} {r.get('versionCodes')} {r.get('status')}；說明 {len(n)} 語；zh-TW：{n.get('zh-TW')}")
print('::notice title=封閉測試軌::' + '%0A'.join(msg))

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

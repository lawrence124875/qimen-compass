#!/usr/bin/env python3
"""查 App 各測試軌的審查狀態（唯讀：不開編輯、不送審、不改版本）。
SA=服務帳戶 JSON PKGS=套件名（逗號分隔） [TRACKS=alpha,production] python3 play_review_status.py
每個版本輸出一行：REVIEW|套件|測試軌|版本|狀態代碼|中文"""
import json, os, sys
from google.oauth2 import service_account
from google.auth.transport.requests import AuthorizedSession

ZH = {'DRAFT': '草稿', 'NOT_SENT_FOR_REVIEW': '尚未送審', 'IN_REVIEW': '審查中',
      'APPROVED_NOT_PUBLISHED': '已通過，等手動發布', 'NOT_APPROVED': '被退件',
      'PUBLISHED': '已通過並發布', 'QUEUED': '排隊等前一版審完'}
s = AuthorizedSession(service_account.Credentials.from_service_account_info(
    json.loads(os.environ['SA']), scopes=['https://www.googleapis.com/auth/androidpublisher']))
bad = 0
for pkg in filter(None, os.environ['PKGS'].replace(' ', '').split(',')):
    for track in filter(None, (os.environ.get('TRACKS') or 'internal,alpha,production').replace(' ', '').split(',')):
        r = s.get(f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{pkg}/tracks/{track}/releases', timeout=60)
        if r.status_code not in (200, 204):
            print(f'REVIEW|{pkg}|{track}|-|HTTP_{r.status_code}|{" ".join(r.text.split())[:200]}')
            bad = 1
            continue
        rel = r.json().get('releases', []) if r.status_code == 200 else []  # 204＝這個軌沒有版本
        for x in rel:
            st = x.get('releaseLifecycleState', 'UNSPECIFIED').replace('RELEASE_LIFECYCLE_STATE_', '')
            vc = ','.join(str(a.get('versionCode')) for a in x.get('activeArtifacts', []))
            print(f"REVIEW|{pkg}|{track}|{x.get('releaseName')} ({vc})|{st}|{ZH.get(st, '不明')}")
        if not rel:
            print(f'REVIEW|{pkg}|{track}|-|NONE|沒有版本')
sys.exit(bad)

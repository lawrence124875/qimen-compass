#!/usr/bin/env python3
"""在 Wear OS 模擬器上逐語言截手錶羅盤（wear_screenshots.yml）。
  python3 tools/wear/shots.py <demo json 資料夾> <輸出資料夾>
每語兩張：1＝面向此刻最佳吉方（綠＋金框）、2＝面向凶方（紅），檔名 <代碼>/1_good.png、2_bad.png。"""
import json, pathlib, subprocess, sys, time

src, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
PKG = 'com.lclab.qimen'
ACT = f'{PKG}/com.lclab.qimen_compass.wear.WearCompassActivity'

def adb(*a, **k):
    return subprocess.run(['adb', *a], check=True, **k)

adb('shell', 'settings', 'put', 'system', 'screen_off_timeout', '1800000')
adb('shell', 'svc', 'power', 'stayon', 'true')

def launch(lang, heading):
    """啟動並等到手錶羅盤真的在前景（剛開機時系統會先顯示 Starting…）。"""
    for _ in range(10):
        adb('shell', 'am', 'force-stop', PKG)
        adb('shell', 'am', 'start', '-W', '-n', ACT, '--es', 'qm_demo', lang, '--ef', 'qm_heading', str(heading))
        time.sleep(3)
        focus = adb('shell', 'dumpsys', 'window', capture_output=True, text=True).stdout
        if 'WearCompassActivity' in next((l for l in focus.splitlines() if 'mCurrentFocus' in l), ''):
            time.sleep(1.5)
            return
        time.sleep(5)
    raise SystemExit(f'{lang}：手錶羅盤沒有出現在前景')

# 暖機：開機後第一次啟動常停在系統的 Starting… 畫面
launch('zh-Hant', 0)
time.sleep(10)
now = int(time.time() * 1000)
for f in sorted(src.glob('*.json')):
    d = json.loads(f.read_text(encoding='utf-8'))
    slot = next(s for s in d['slots'] if s['s'] <= now < s['e'])
    tones = [p[1] for p in slot['p']]
    good = slot['b'] if slot['b'] >= 0 else next((i for i, t in enumerate(tones) if t > 0), 0)
    bad = next((i for i, t in enumerate(tones) if t < 0), (good + 4) % 8)
    (out / f.stem).mkdir(parents=True, exist_ok=True)
    for name, sector in (('1_good', good), ('2_bad', bad)):
        launch(f.stem, sector * 45 + 8)
        png = adb('exec-out', 'screencap', '-p', capture_output=True).stdout
        (out / f.stem / f'{name}.png').write_bytes(png)
    print(f.stem, '吉方', good, '凶方', bad)

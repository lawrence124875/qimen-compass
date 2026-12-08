#!/usr/bin/env python3
"""Wear OS 商店截圖專用（wear_screenshots.yml）：把 android/wear 的手錶羅盤改成示範模式，只用在截圖用的 debug 建置，不進正式版。
啟動時帶 --es qm_demo <語言代碼> --ef qm_heading <度數>：讀 assets/demo/<代碼>.json，固定朝向、不讀指南針與手機資料。"""
import pathlib

p = pathlib.Path('android/wear/src/main/kotlin/com/lclab/qimen_compass/wear/WearCompassActivity.kt')
s = p.read_text(encoding='utf-8')

def sub(old, new):
    global s
    assert s.count(old) == 1, old
    s = s.replace(old, new)

sub('    private var lastBuzzSector = -1\n',
    '    private var lastBuzzSector = -1\n    private var demo = false\n    private var demoHeading = 0f\n')
sub('        setContentView(view)\n',
    '        setContentView(view)\n'
    '        intent.getStringExtra("qm_demo")?.let { n ->\n'
    '            demo = true\n'
    '            demoHeading = intent.getFloatExtra("qm_heading", 0f)\n'
    '            data = WearData(JSONObject(assets.open("demo/$n.json").bufferedReader().readText()))\n'
    '        }\n')
sub('        super.onResume()\n', '        super.onResume()\n        if (demo) { refresh(); return }\n')
sub('        view.slot = data?.slotAt(System.currentTimeMillis())\n',
    '        view.slot = data?.slotAt(System.currentTimeMillis())\n        if (demo) view.heading = demoHeading\n')
p.write_text(s, encoding='utf-8')
print('示範模式已套用')

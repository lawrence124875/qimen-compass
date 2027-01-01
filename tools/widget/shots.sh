#!/usr/bin/env bash
# 模擬器截圖：大尺寸小工具各種組合（名稱 語言 顯示盤面 寬 高 項目）。
set -euo pipefail
mkdir -p widget_shots
adb install -r /tmp/widget.apk
shot() {
  adb shell am force-stop com.lclab.qimen
  timeout 60 adb shell am start -W -n com.lclab.qimen/com.lclab.qimen_compass.QimenWidgetPreviewActivity \
    --es lang "$2" --ez board "$3" --ei w "$4" --ei h "$5" --es items "$6"
  sleep 2
  local top
  top=$(adb shell dumpsys activity activities)
  grep -q "ResumedActivity.*QimenWidgetPreviewActivity" <<< "$top" || { echo "::error::$1 畫面開啟失敗"; adb logcat -d -s AndroidRuntime:E | tail -30; exit 1; }
  adb exec-out screencap -p > "widget_shots/$1.png"
}
# 放上真的小工具（模擬桌面），再由 App 改設定，確認有跟著變：
# host0＝放置時個別設定「盤面＋2 項」；host1＝App 套用「不顯示盤面、3 項」（走廣播）；host2＝再套用 6 項（直接重畫）
PKG=com.lclab.qimen
adb shell appwidget grantbind --package $PKG --user 0
host() {
  timeout 60 adb shell am start -W -n $PKG/com.lclab.qimen_compass.QimenWidgetHostActivity
  sleep 3
  adb exec-out screencap -p > "widget_shots/$1.png"
}
adb logcat -c
host host0
for n in 1 2; do
  adb shell am force-stop $PKG
  timeout 60 adb shell am start -W -n $PKG/com.lclab.qimen_compass.MainActivity --ez enable-software-rendering true
  sleep 12
  if [ $n = 2 ]; then for _ in 1 2 3 4 5 6; do adb shell input swipe 500 1800 500 300 150; done; sleep 2; fi
  adb exec-out screencap -p > "widget_shots/probe$n.png"
  host host$n
done
id=$(adb shell dumpsys appwidget | grep -A3 "hostId=7\|hostId:7" | grep -oE "id=[0-9]+" | head -1 | cut -d= -f2 || true)
timeout 60 adb shell am start -W -n $PKG/com.lclab.qimen_compass.QimenWidgetConfigActivity --ei appWidgetId "${id:-3}"
sleep 2
adb exec-out screencap -p > widget_shots/config.png
adb logcat -d | grep -iE "AndroidRuntime|flutter|AppWidget" | tail -40

shot board2 zh true 330 380 door,next
shot items6 zh false 330 380 door,next,color,msg,term,pday
shot items6min zh false 250 250 door,next,color,msg,almanac,pday
shot items5 zh false 330 380 door,next,color,msg,pcolor
shot items3 zh false 330 380 door,next,color
shot items6de de false 330 380 door,next,color,msg,term,pday

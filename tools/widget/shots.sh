#!/usr/bin/env bash
# 模擬器截圖：大尺寸小工具各種組合（名稱 語言 顯示盤面 寬 高 項目）。
set -euo pipefail
mkdir -p widget_shots
adb install -r /tmp/widget.apk
shot() {
  adb shell am force-stop com.lclab.qimen
  adb shell am start -W -n com.lclab.qimen/com.lclab.qimen_compass.QimenWidgetPreviewActivity \
    --es lang "$2" --ez board "$3" --ei w "$4" --ei h "$5" --es items "$6"
  sleep 2
  local top
  top=$(adb shell dumpsys activity activities)
  grep -q "ResumedActivity.*QimenWidgetPreviewActivity" <<< "$top" || { echo "::error::$1 畫面開啟失敗"; adb logcat -d -s AndroidRuntime:E | tail -30; exit 1; }
  adb exec-out screencap -p > "widget_shots/$1.png"
}
shot board2 zh true 330 380 door,next
shot items6 zh false 330 380 door,next,color,msg,term,pday
shot items6min zh false 250 250 door,next,color,msg,almanac,pday
shot items5 zh false 330 380 door,next,color,msg,pcolor
shot items3 zh false 330 380 door,next,color
shot items6de de false 330 380 door,next,color,msg,term,pday

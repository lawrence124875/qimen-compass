# 奇門羅盤 HANDOFF（規格＋交接）

> 2026-12-08：LC Lab 已建總部私人 repo `lawrence124875/lc-lab-hub`（OWNER-CONTEXT.md 共用規則、PROJECTS.md 專案索引）。開工前先讀總部，再讀本檔。

> 每個新討論串、每次 Claude Code session 都先讀這份。完成的待辦直接刪除，只留現況。
> **PR 一律自動合併**（Lawrence 2026-12-11 指示）：在分支開 PR、Actions 檢查全過就直接合併，不必再問；送審、上架仍要等 Lawrence 決定。
> 工作分工：程式、文件、CI 都由 Claude Code 雲端 session 處理（commit 到 main）；chat 只做討論與後台設定。

## 0. 基本資料（暫定，可改）
- App 名稱：奇門羅盤（英文 Qimen Compass），開發者 LC Lab，package `com.lclab.qimen`
- Repo：`qimen-compass`（公開：程式碼＋本檔）／`qimen-content`（私人：判讀文句、規則 JSON、build Releases）
- 技術：Flutter，Android 優先，保留 iOS 相容；架構模組化
- 沿用現有資源、不額外花錢：GitHub、Play Console、Firebase 免費方案（與另外兩個 App 共用，Remote Config 用 `qm_` 前綴）、AdMob、RevenueCat
- **多語：16 語**（2026-12-07 起），語言清單與 i18n 架構比照謙卦（見 iching-content HANDOFF）。奇門術語（八門、九星、八神、宮名）在非中文介面一律保留中文，加上拼音與一句意譯，例如「生門 Sheng Men（Gate of Life）」；判讀文句庫照語言分檔
- **App 內不使用 AI**：全部用規則引擎＋模板文字，可以離線使用
- APK、AAB 絕對不放公開 repo 的 Artifacts；build 一律上傳到 `qimen-content` Releases（Secret `BUILDS_REPO_TOKEN`，做法比照謙卦）
- 機械性工作（下載、測試、建置）交給 GitHub Actions 執行，只回報摘要

## 1. 產品定位
奇門遁甲的「工具型」App，核心是把**排盤疊在現實方位上**：手機指南針加上八門，可以即時知道各門在哪個方向；居家用九宮對應到房間。
與謙卦（易經、梅花、紫微、八字）分開成兩個 App，彼此互相導流；謙卦內放一個入口連到本 App 的商店頁。

## 2. 版本路線
| 版本 | 內容 |
|---|---|
| V1 | 時家轉盤排盤、奇門羅盤、出行訣（走路、跑步、喝水計時）、吉時推播 |
| V1.5 | ~~擇時擇日、年盤、月盤~~（完成）、宅盤九宮（站中心點標記房間＋拍平面圖套用） |
| V2 | 事類占卜（求財、事業、感情、考試、失物、官司、健康）、失物方位接羅盤（✓ run 11） |
| V3 | 主客分析（宜先動或後動、宜攻或宜守）；日家盤 |
| 延伸（§12 P1–P8） | 地圖八門、目的地吉凶、搬家方位、辦公室九宮、床位朝向、尋人尋寵物、本命盤、流年流月、合盤、個人吉方、奇門黃曆、桌面小工具、分享圖卡、盤面點擊解說、增課 |

## 3. 排盤引擎（`lib/engine/`，純 Dart、不依賴 UI）
- 盤的時間單位做成參數：`PanUnit { hour, day, month, year }`，已實作 hour、month、year
- 曆法：使用 `lunar`（6tail）套件取得節氣與干支；包成 `CalendarService`，日後可以抽成共用套件
- 時家轉盤：
  - 陽遁：冬至到芒種；陰遁：夏至到大雪
  - 定元：預設**拆補法**，可以切換**置閏法**。拆補法以符頭（最近的甲日或己日）的地支決定：子午卯酉＝上元、寅申巳亥＝中元、辰戌丑未＝下元
  - 局數表（上／中／下元）：
    - 陽遁：冬至、驚蟄 1/7/4；小寒 2/8/5；大寒、春分 3/9/6；立春 8/5/2；雨水 9/6/3；清明、立夏 4/1/7；穀雨、小滿 5/2/8；芒種 6/3/9
    - 陰遁：夏至、白露 9/3/6；小暑 8/2/5；大暑、秋分 7/1/4；立秋 2/5/8；處暑 1/4/7；寒露、立冬 6/9/3；霜降、小雪 5/8/2；大雪 4/7/1
  - 地盤排三奇六儀 → 依時柱找旬首求出值符、值使 → 排天盤九星、人盤八門、神盤八神（陽遁順排、陰遁逆排）
  - 中五宮寄坤二宮
  - 輸出：每宮的天干（天盤、地盤）、九星、八門、八神，加上空亡、馬星、伏吟、反吟、門迫、擊刑、入墓的標記
- 時間設定：時區、**真太陽時**開關（依經度修正）、子時換日（早子時／晚子時）、**扣除夏令時間**（1.12.0，預設開，見 §12）
- **驗證**：建立 `test/golden/`，至少 30 組測試盤（跨陰陽遁交界、節氣交界、子時），用 CI 跑；已有 35 組，由開源 kinqimen 產生並交叉比對（見 `test/golden/README.md`），不需 Lawrence 另外指定軟體

## 4. 奇門羅盤（V1）
- 套件：`flutter_compass`（方位角）、`sensors_plus`（磁力計）
- 後天八卦九宮，每宮 45°：坎北、艮東北、震東、巽東南、離南、坤西南、兌西、乾西北
- 畫面：整個八門盤依 heading 反向旋轉，讓盤面對準現實方位；中央放固定指針，顯示「前方：○門（吉／平／凶）」
  - 吉：開、休、生；平：杜、景；凶：死、驚、傷
- 北方基準：預設**磁北**，可以切換**真北**（磁偏角用 WMM 計算，候選套件 `geomag`）
- 干擾偵測：磁場強度超出 25–65 μT 或抖動過大時，提醒使用者遠離金屬和家電；顯示精度等級；提示畫 8 字校準、手機要平放
- 「找吉門」：選一個門 → 箭頭引導使用者轉向
- 北方基準三選項（2026-11-21）：真北（預設）／磁北／建築座向（`building_facing.dart`、`building_page.dart`、`north_mode_sheet.dart`）。建築座向：衛星地圖點最長外牆兩端（≥10 m，可改手動輸入角度），依地點存 `qm_buildings`；「對牆」需平放靜止，取最近 90° 牆向後改陀螺儀，3 分鐘提示重對；可選真北或磁北輸出（依地點座標 WMM 扣磁偏角）；無定位可手選城市。
- 各功能各自記住北方基準（2026-11-21 使用者要求，取代「宅盤沿用羅盤」）：`NorthFeature`（compass／map／travel／house）＋`BuildingStore.modeFor/saveModeFor`（羅盤沿用舊鍵 `qm_compass_north_mode`，其他 `qm_north_mode_<feature>`）；預設＝建議：羅盤、地圖、出行訣真北，宅盤建築座向。共用元件 `north_mode_selector.dart`（三按鈕、★建議、目前模式說明、? 開完整說明）。羅盤以外用 `HeadingTracker.of(feature)`（宅盤 `instance`）；`HeadingPanel(feature:, showHeading:, showLock:)` 放在宅盤、出行訣計時頁、羅盤地圖。建築座向：宅盤用每間房子綁定的地點（`qm_house_building`），其他功能用 `qm_building_selected`。地圖頁預設「羅盤疊圖」：`CompassDial`（compass_page.dart）半透明疊在中央，鏡頭鎖定目前位置且 bearing＝手機真北方向（每 1° 更新，盤面同角度），此時隱藏扇區；關掉回到北朝上＋扇區＋朝向指針 polyline（每 2°）。搜尋地址會自動關疊圖；下方設定區限高 30% 可捲動。1.7.2：日家奇門 `juDay`（60 日一局，冬至／雨水／穀雨後甲子起陽一／七／四，夏至／處暑／霜降後陰九／三／六，以日柱排）；羅盤、首頁可選時日月年盤；盤面（羅盤、九宮格、宅盤扇區）標方位與五行；宅盤標記頁可選盤面跟手機轉（`qm_house_rotate_board`，`BearingWheel.upBearing`）；宅盤使用說明 `house_guide_page.dart`。左上顯示面向宮位／度數／基準。舊版宅盤量的方位是磁北。1.7.3：CompassDial 有 backdrop（疊地圖）時文字加粗放大＋底色描邊；地圖選點卡有清除鈕；目的地頁此刻非吉時顯示化解卡（destRemedy*，帶入此刻開休生門方位）；出行訣情境下方顯示涵蓋說明（TravelText.cover）。1.8.1：羅盤地圖可選時日月年盤（`_unit`，扇區顏色與疊圖跟著換）。1.8.2：羅盤頁、宅盤頁、宅盤標記頁的盤面固定在上方（Column＋Expanded ListView），標記頁「標記這個方向」等操作固定在盤面正下方。1.8.3：地圖搜尋＝手機內建 geocoder＋Nominatim（附近優先 viewbox、結果依距離排序、清單顯示距離）並存「從 Google 地圖找」（`maps_link.dart`：解析分享文字／連結，短網址手動追轉址取 !3d!4d、q=、@ 座標；Android 由 MainActivity 頻道 `qm/share` 接收 ACTION_SEND text/plain，開新的 MapPage(sharedText)；iOS 用複製連結→貼上）。1.8.4：iOS 加 Apple 地圖地點搜尋（本地插件 `packages/qm_places`，MKLocalSearch，頻道 `qm/places`，附近 50 km 偏好），結果排在最前。
- 1.8.0（2026-11-23，使用者貼的五盤用法、四要素、五行生剋資料）：課程 17 課，新增 wuxing（五行生剋）、yongshen（問事四步驟）、wupan（五種盤分工）、jujia（居家四心法）；課末按鈕新增 divination／house／glossary。圖鑑加八門宜忌（meaning `bm:`）與五行速查（`wx:`，`wuXingKeys`）。宮位詳情（`showPalaceSheet`，盤面與宅盤共用）加「五行與化解」：`DoorPalaceRelation`（宮生門、門生宮、比和、門剋宮、宮剋門，內容鍵 `gm:`）、建議擺放（`place:`）、方位用法（`use:吉／平／凶`，吉門無化解時加催旺物 `boostElement`）、`CureBlock`。擇時新增 reconcile（休＋六合）、visitElder（休＋值符）、compete（傷＋九天）、debt（傷＋值符）、publicity（景＋九天）。宅盤「大門吉時」`door_hours.dart`：大門＝名稱等於房間預設第一項的標記，否則坐向大門法取向的宮；`doorLuckyHours`（direction.dart）掃 24 個時辰取開休生且方位吉；推播 id 1320–1325、時辰前 15 分、開關 `qm_door_hours_on`，`HouseStore.onChanged` 觸發重排。核對結論：八門隨值使跳宮（非順時針）、凶門化解依五行洩、九星沿用傳統分級（輔禽心大吉、任沖小吉）。
- **⚠ 每次出版前確認 WMM 有效期**：磁偏角用 `geomag` 內建 WMM2025 係數，有效到 2029-12-31，不會自動更新。NOAA 約 2029-12 發布 WMM2030，屆時更新 `geomag`（或換係數）並出新版。`wmm_expiry.yml` 每月檢查，2029-09 起自動開 issue 通知；`check.yml` 同期也會出警告。
- 顯示下一個時辰的門位預覽，並倒數到換局

## 5. 出行訣（V1）
- 選擇事類 → 列出當下與接下來的吉時與吉方 → 用羅盤導航往吉方走
- 走路、跑步模式：15–30 分鐘計時加計步（`pedometer`）
- 喝水法：在吉方靜置水杯的計時提醒
- 吉時推播（`flutter_local_notifications`）
- 手錶出行訣（2026-12-11，PR #75 已合併到 main）：WearSync 資料 v2，每時辰附五事類吉方 `x`、`events`、`levels`、`timer`；手錶點一下進出行訣頁（上換事類、中回羅盤、下 15 分計時），非吉時顯示下一個吉時，面向吉方震動、計時結束長震。方位免費，計時維持訂閱限定（Lawrence 12-11 決定，`qm_wear_travel_premium`＝1 不改）。手錶不計步；計時只在 App 開著時進行。

## 6. 宅盤九宮（V1.5）
- 找門位只需要「中心點＋正北」；坐向只影響宅命判讀
- 坐向定法讓使用者選：自家門（預設）、最大採光面、大樓坐向；透天厝用一樓大門。每個選項附一句說明
- 三種輸入方式：
  1. 站在中心點量北方，再把手機對準各個房間方向按「標記」，記錄角度後換算成所在宮位
  2. 拍平面圖：拖曳四角校正 → 設定北方（看圖上指北針，或手機貼牆量一次）→ 自動算中心（重心，可以手動微調）→ 套上九宮格
  3. 簡易手繪：拖拉長方形拼出房間
- 疊加的盤：年盤、月盤（看格局）；時盤（擇時佈局）
- 入宅時間、大裝修時間為選填：有填就顯示宅命盤；只填日期就用日盤；沒填就只看年盤
- 提醒使用者在干擾少的地方（門口、陽台）量北方，量完鎖定

## 7. 擇時擇日（V1.5）
- 掃描未來 N 天的時盤，依事類規則給每個時段打分數，列出前 5 名，可以加入手機行事曆
- 計分項目：用神門落宮旺相、無空亡、無門迫、無伏吟反吟、有吉格加分；可選擇加入使用者生辰（日干、年命）
- 情境（`ZeShiEvent`）：簽約、開幕、面試、相親、訂婚、遠行、結婚（休生＋六合）、入宅搬家（生＋九地）、動土裝修（生＋九地）、買房買車（生開＋太陰）、求財投資（生＋值符）、考試（景＋九天）、就醫手術（生開＋太陰，天心星加分 `favoredStar`）、談判訴訟（開景＋值符）、自訂（使用者選門與神，`ZeShiSpec`）

## 8. 事類占卜（V2）
- 依提問時間起局 → 選事類 → 抓出用神 → 規則判斷 → 組合模板文句
- 用神對照表做成 JSON 設定檔，可以切換流派（例如感情看休門，或看六合、乙庚）
- 預設用神：求財看生門、感情看休門、事業看開門、考試看景門、失物看時干與六合
- 失物：直接接羅盤顯示方位
- 規則表與文句庫放在 `qimen-content`，分批累積
- 上架合規：官司、健康類問題要加「僅供參考」聲明

## 9. 主客分析（V3）
- 天盤為客、地盤為主，比較兩者旺衰 → 判斷宜先動或後動、宜攻或宜守
- 對照我方（日干）、對方（時干）、事情三方的生剋，輸出固定建議文句；不做開放式推演

## 10. 商業模式（2026-11-19 定案）
- 免費（無限）：時盤、羅盤找吉門、盤面點擊解說、今日黃曆、桌面小工具、地圖八門（以目前位置）；出行訣每天 1 次＋看廣告 1 次；入門課前 2 課（content `free`）；吉時推播每天 1 則；紀錄 30 則、近 30 天；還原備份
- 訂閱功能「完整體驗 1 次」（`requirePremium`，之後開訂閱頁）：朝向、本命盤／流年、月盤年盤（`pan_month_year`）、備份
- 1.6.0 訂閱平衡（2026-11-20 定案）：原則＝每天用的基本功能免費（羅盤、時盤、黃曆、基本小工具、出行訣），一次性需求只給等級，付費版要有每天／每月更新的個人化內容。
  - 搬家、合盤、目的地、宅盤改 `peekPremium`（`MePage.openPeek`）：第一次完整體驗，之後 搬家＝今明年等級＋吉月數、合盤＝等級、目的地＝現在吉凶、宅盤＝各宮等級；詳解 `PremiumLockCard`。
  - 今日個人運（`engine/personal_day.dart`、`features/personal/personal_day_card.dart`，此刻頁、功能 id `personal_day`）：今天各時盤年命宮中位數＋個人吉時（最多 3）＋目前大運天干落日盤宮。免費只給等級；小工具項目 `pday`（訂閱）。
  - 看廣告解鎖（`AdUnlock`）：問事、擇時詳解（本次進入有效）、今日個人運（當天有效），每項每天 `qm_free_ad_unlock_per_day`（預設 1，0＝關）。一次性功能不給看廣告。
  - 續訂點：本命報告流月（未來 12 個節）；宅盤流月提醒 `HouseMonthReminder`（訂閱、節前一晚、id 1310–1312、有存宅盤才排）；訂閱戶每日提醒多一行個人吉時（`DailyReminder.premium`）。
- 「先給等級、詳解需訂閱」（`peekPremium` ＋ `PremiumLockCard`）：問事（決斷與等級可看，方位、應期、宜忌、盤面上鎖；免費重看紀錄也上鎖）、擇時（時間與等級可看，方位、理由、盤面、行事曆、存紀錄上鎖）
- 1.2.0 新功能：免費＝今日吉色（日干＋日支五行等權排序，1.10.5 起；個人吉色改用本命日主）、發訊息時機、神煞與十二長生圖鑑；訂閱＝個人吉色（`requirePremium('lucky_personal')`）、擇時靜坐冥想／營業時段（沿用擇時 peek）、開運擺件與化解（宅盤內）、談判座位與朝向化解（朝向內）
- 1.3.0 新功能：家人盤免費，免費版可存 `qm_free_family_max`（預設 1）位家人、訂閱無限；節氣與重要日提醒免費，「日沖家人生年」那一行訂閱才有（`qm_free_alert_clash`=1 改免費）；手錶羅盤預設免費（`qm_wear_premium`=1 改訂閱，手錶顯示「訂閱後可用」）
- 其他：應驗統計上鎖；課程 `CourseAccess.paywallEnabled = true`（main.dart 同步訂閱狀態）；推播則數上限 `TravelReminders.maxPerDay`；安裝後第 1、2 天各提示一次年訂 7 天試用（`trial_prompt.dart`；2026-12-21 由第 3、7 天提前，Remote Config 條件 qimen_android 已發布同值）
- Remote Config：`qm_free_travel_per_day`、`qm_free_rewarded_per_day`、`qm_free_record_max`、`qm_free_record_days`、`qm_premium_preview_once`、`qm_free_notify_per_day`、`qm_trial_prompt_day1/2`（0＝不提示）、`qm_free_family_max`、`qm_free_alert_clash`、`qm_wear_premium`、`qm_free_ad_unlock_per_day`、`qm_wear_travel_premium`（1＝手錶出行訣計時需訂閱，預設 1）、`qm_onboard_trial`（新手試用提示，預設 1）；功能開關另有 `qm_feature_family／alerts／wear／bazhai`
- 訂閱：去除廣告與以上全部。Play 商品 `qm_premium_monthly`（基本方案 monthly，USD 3.99／TWD 99）、`qm_premium_yearly`（yearly，USD 24.99／TWD 590，優惠 `trial-7d-yearly` 7 天試用），與謙卦同價。RevenueCat 專案 `qimen`：權限 `premium`、Offering `default`（$rc_monthly、$rc_annual）
- 新手試用提示（1.11.1，2026-12-14；約九成使用者第 7 天前就離開）：`lib/shared/premium/onboard_trial.dart`。免費版第一次完整結果（`ensureCanUse` 的 firstEver＝出行訣第一次、`peekPremium` 的 preview、`MePage.openPremium` 的 preview）呼叫 `OnboardTrial.arm` → `OnboardTrial.observer`（掛在 `app.dart` 的 navigatorObservers）把下一個推上的頁面當結果頁（過場插頁被 removeRoute 不算）→ 結果頁 pop、最上層是一般頁面才跳，一輩子一次（`qm_onboard_trial_shown`）。面板與文字沿用 `TrialPrompt.showSheet`（trialPrompt*），主按鈕 `openPaywall(source: 'onboard_trial')`。**不重複規則**：新手提示跳過 → 第 1 個天數（預設第 3 天）不提示、第 2 個（第 7 天）照常；天數提示已跳過 → 不再跳新手提示。準備狀態只在記憶體：在結果頁直接關 App 就不跳（天數提示當備援）。Remote Config `qm_onboard_trial`（預設 1，0＝關）；統計 `qm_onboard_trial`（action shown／tap／dismiss，from＝功能 id）。測試 `test/premium/onboard_trial_test.dart`、`free_plan_test.dart`。
- 評分邀請（2026-12-11 改，`lib/services/rate_app.dart`）：開 App 只記使用天數；存下紀錄後、回顧選「應驗」後才請求（用滿 5 天、安裝滿 7 天、間隔 120 天）。不給任何評分獎勵。

## 11. 待決事項
- [x] App 名稱：奇門羅盤／Qimen Compass（2026-11-18 定案）
- [x] 訂閱價格（2026-11-18 定案，同謙卦）
- 付費牆與測試購買：Lawrence 手機實測成功（2026-12-28）。
- 正式版 2026-12-11 已上架（封閉測試與正式版申請已完成）。
- 共用上傳工具（2026-12-14）：`.github/workflows/play_upload_lclab.yml`＋`tools/store/play_upload_any.py`，workflow_dispatch 輸入 pkg／repo／tag，從私人 repo Release 下載 AAB 上傳到 Play（預設 internal，`check_only` 只查權限與最大 versionCode）。謙卦、塔羅、英文 App 都用它；服務帳戶 `PLAY_SERVICE_ACCOUNT_JSON` 沒有正式版權限（commit 403），正式版要在 Play Console 從程式庫新增。
- Play Console 現況（2026-11-19）：應用程式內容、商店資訊 14 語（含 pt-PT、es-ES、es-US）、內部測試 v1 已發布；即時開發人員通知主題 `projects/learning-english-5ea8b/topics/Play-Store-Notifications`（與謙卦共用）；RevenueCat 專案 `qimen` 服務帳戶與通知已連線。AAB 版本代碼 = run_number

## 12. 下一步
- 1.14.1（2027-01-02；PR #130、android run152、iOS run63；手機 152、Wear 1000152 已送審正式版）：使用者 Redmi Note 8 回報「全部小工具改用這裡的設定」沒變動。Android 11、13 模擬器用真的 AppWidgetHost 測不出來（廣播與直接重畫都正常），使用者發現關掉 App 再開就會更新（冷啟動走直接重畫），所以設定有存好，研判是 MIUI 擋小工具更新廣播（01-02 使用者實機確認修好）。處理：改設定後由 App 直接重畫（`qm/widget` 頻道 `refresh`，失敗才走廣播）；設定頁最下面列出這個 App 已放的小工具，點了個別修改（Android 11 以下沒有長按修改），一個都沒有時明說。手錶 `androidx.fragment` 1.1.0 → 1.8.5（Play SDK 過舊警告；手機版已是 1.7.1）。
- 1.14.0（2027-01-01，使用者要求提前出版；#124、#125、#126、#128；android run151、iOS run62；手機 151、Wear 1000151 已送審正式版）：「我的」加年度運勢報告固定入口；此刻頁年度卡片的 ✕ 改成收折（使用者要求，不讓功能像消失），沿用原隱藏鍵，隱藏過的人會看到收折的一行；大（4×4）小工具可關掉九宮盤改選最多 6 項（下一條）。
- 大小工具九宮盤開關（2027-01-01，使用者要求）：顯示九宮盤＋2 項，或不顯示、最多 6 項（3 項以內一欄大字、4–6 項兩欄）。預設存 `qm_w_def` 的 `board`（字串 "0"＝不顯示），Android 各小工具自訂存 `qm_w_cfg` 的 `b`；沒有值一律顯示，舊小工具不變。版面 `qimen_widget_l_items`／`_line`／`_item`。iOS 同步支援。改小工具版面時 `widget_preview.yml` 會在模擬器畫出大尺寸各種組合，圖在 `widget-preview` 分支。
- 1.13.1（2026-12-30，PR #118，使用者要求直接出版送審）：匿名統計與當機報告依地區預設（2026-12-30 使用者定案）。歐洲經濟區、英國、瑞士預設關、自己打開才蒐集；其他地區預設開。使用者選過的一律保留。地區用 Google UMP 查（`AdMobAds.consentRequired`，訂閱戶也查、不跳表單），記在 `usage_sharing.json`；查到前不蒐集、事件先留在記憶體。回過廣告表單不算同意統計。原生預設關閉寫在 `patch_firebase.sh`、`patch_ios.sh`。隱私權政策已寫「1.13.0 之後的版本」。
- 1.13.0（2026-12-29）＝年度運勢報告、每月應驗回顧（PR #105）＋吉時加入行事曆、多人共同擇時（PR #104，見下一條），四項合成一版出版。12-29 使用者決定不等 1.12.0 過審，android run134（手機＋Wear）與商店文字、截圖一起送審。商店文案在 `tools/store/aso_listing_annual.py`（最後套用，超過 4000 字自動刪次要行）；截圖每語 8 張（Play 上限），第 2 張是年度運勢，示範生日只套在這張。搜尋關鍵字（年度運勢、2027、占星、婚嫁、搬家、八卦）在 `tools/store/aso_listing_keywords.py`（最後套用），**每年 12 月把年份與干支生肖改成下一年再跑 `store_screenshots.yml`**。
  - 年度運勢報告：`engine/annual_report.dart`（立春換年；年盤看總評、事業／財運／感情、全年吉方；12 個節的月盤看每月，計分沿用 `PersonalEngine.fortune`、`DirectionPlanner.judge`，與本命報告一致）、`features/personal/annual_report_page.dart`（含分享圖卡，不放生日）。立春前 60 天起預設看新年度；此刻頁入口卡只在立春前 45 天～後 25 天出現、可收折。功能 id `annual_report`。
  - 每月應驗回顧：`core/records/monthly_review.dart`（依記下的月份；符合 1、部分符合半；同類滿 3 則才比較）、`features/records/monthly_review_page.dart`，入口在紀錄頁。功能 id `monthly_review`。月初提醒 `MonthlyReviewReminder`：每月 1 日 20:00、id 1330，該月有紀錄才排，開關在回顧頁。
  - 免費：年度總評等級＋順月／留意月數、回顧則數與待填清單、月初提醒。訂閱（第一次完整體驗）：年度各方面、吉方、12 個月；符合率、分類比較、上月對照。都不給看廣告解鎖。
- 吉時加入行事曆＋多人共同擇時（2026-12-29，併入 1.13.0 出版）：
  - 共用面板 `features/calendar/add_to_calendar.dart`（`showAddToCalendar`）：擇時、多人擇時、家人盤、今日個人運、出行訣都用它，新的吉時列表也沿用。提醒由 App 通知（`SlotReminders` id 1500–1549，0／15 分／1 小時／1 天前，記住上次選擇），因為 Android 行事曆 intent 不能帶提醒；不跟每日重排。「傳給家人」分享 `.ics`（`ics.dart`，UTC 時間），也是沒有行事曆 App 時的備援。不要求行事曆權限。
  - 多人擇時做在擇時頁內（`ZeShiPlanner.scan(people:)`、`PersonFit`）：選家人＋「加入我的生辰」；同一用神門對每人評分，整體取最低的一位，同分看總分；當天沖生年者最多「小阻」（`clashCap`）。不知道出生時間者不計本命吉方。家人盤有入口 `ZeShiPage(joint: true)`。
  - 免費／訂閱：沿用擇時 peek（`zeshi`）與家人人數上限，沒有新額度：免費＝時間與整體等級、可存 1 位家人（自己＋1 人）；訂閱＝每人詳解、方位、理由、行事曆與不限人數。原本就免費看得到的時段（家人盤、出行訣）加入行事曆也免費。統計 `qm_calendar`（source、action、lead）。
  - 未實機測試：各廠牌行事曆開啟、iOS 存入。
- 1.12.0（2026-12-29，全面檢查 11 項，含 1.11.5 的小工具提速）：
  - 夏令時間：`engine/zone_clock.dart` 由前後約 9 個月的時差推標準時差；`TimeSettings.offsetAt`（排盤）與 `wallOffsetAt`（只用於「今天」「7–21 點」）。一律用 `AppSettings.timeSettingsAt(t)`＋`juMethod`，不要自己組 `TimeSettings(utcOffset:)`。時辰結束用 `ChuXingPlanner.slotEnd`，不要寫死加 2 小時。
  - 紀錄與問事在 `meta.basis` 存當時的排盤依據，重看用 `AppSettings.fromBasis`；舊紀錄沒有 basis，照手機鐘面。
  - 推播 id：出行訣每日 1400–1459（舊 1100–1159）、逐則 1020–1039、計時結束 1040、每日 1050–1056、紀錄 1100–1199、重要日 1200–1213、關鍵期 1300–1302、流月 1310–1312、大門 1320–1325、每月回顧 1330、自選吉時 1500–1549。新增推播不可重疊（`test/app/fixes_1_12_test.dart` 會擋）。
  - 重算：`app/app_refresh.dart`，`resumed`＝每次回前景（只做輕的檢查）、`stale`＝換日／6 小時／改排盤設定／改生日／換時區／剛開通知權限（重排推播、小工具、手錶）。新的背景資料掛 `stale`。生日改變監聽 `Profile.changed`。
  - 通知權限：看完新手導覽問一次；設定頁未允許時顯示提示列（`services/notify_permission.dart`）。
  - 羅盤方向只重畫盤面與前方文字；進背景停感測器，鎖定與對牆會解除並提示。
  - 出行訣按「開始」才扣次數，計時中返回要確認；App 被系統關掉時由 `TravelRunning.recover` 補記。
  - 備份 schemaVersion 2 多 `personal`（生日、家人、宅盤含平面圖照片、建築座向），還原只補沒有的。
  - 未實機測試：廣告同意逾時重試、背景停感測器、通知權限流程。
- iOS 小工具（2026-12-31，iOS run60 使用者實機確認修好）：Sideloadly＋免費 Apple ID 沒有 App Group 時，App 把資料壓縮放進共用鑰匙圈（`QimenShared`，`qimen/appgroup` 頻道 `publish`）。提示代碼：W1 讀不到 App 資料、W2 App 還沒存過、W3 資料過期。
- Android 小工具更新安裝後空白（2026-12-31，run148 私人版，疑似三星）：舊小工具完全透明、開 App 不恢復，新增的正常；run147／148 的 dex 與版面完全相同，研判是手機桌面沒重新載入，App 無法保證避免，處理＝重新開機或刪掉重加。PR #126 在 `MY_PACKAGE_REPLACED` 與開 App 時重畫（`refreshAll`），初始版面加提示字，未證實能防止；不單獨出版，隨下次兩週一版。
- 1.11.5（2026-12-29）：小工具開 App 變快。①關掉 Flutter 內建深層連結（`flutter_deeplinking_enabled=false`、iOS `FlutterDeepLinkingEnabled`），否則 qimen:// 網址會讓背景中的 App 每點一次多疊一個首頁；②冷啟動點出行訣時第一個畫面直接是出行訣（`QimenHomeWidget.readyLaunchUri`），首頁之後補建；③`calendar_service.dart` 節氣表每年只算一次、年月柱每節氣只算一次（7 天時辰 120 ms → 1 ms，桌機量測），啟動後重算小工具與推播不再卡。
- 1.11.4（2026-12-28）：修系統導覽列蓋住頁面底部。App 為無邊框畫面，ListView 自訂 padding 就不會自動避開導覽列，新頁面的 body 一律包 SafeArea；bottomNavigationBar 放 AdBanner 時也要包（無廣告時高度為 0）。
- 1.11.3（2026-12-26）：宮位詳情的天盤干、地盤干標五行，「五行與化解」加天地盤生剋與具名格局（`namedStemPatterns`、`stemPairLine`）。生剋只作說明、不計分；盤面維持不變（Lawrence 定案）。坑：`l10n.py hans` 用 opencc-python-reimplemented 會改壞既有簡中，只併入新鍵即可。
- 1.11.1（2026-12-14，PR #80 已合併）＝1.11.0 八宅命卦＋今日吉色（#78、#79）＋新手試用提示；Build Android run 114 成功（qimen-content Release `qimen-android-run114`，Play AAB versionCode 114、手錶 1000114、_personal 2000114），版本資訊 `store/release_notes.txt` 18 語已含三項。12-14 已上傳 internal＋alpha、手錶 wear:internal；Chrome 建正式版 114＋Wear 正式版 1000114（各自一個版本，手錶 AAB 不能放手機正式版）並「重新開始審查」送審（取代審查中的 1.10.4）。iOS 私人版 run49。上線後在 Firebase 看 `qm_onboard_trial` shown→tap 比例與 `qm_paywall_shown` source=onboard_trial。
- 16 語（2026-12-07 加法 fr、義 it、德 de、土 tr、波 pl，1.10.x）：五語商店文案 `tools/store/aso_listing_eu.py`；`store_screenshots.yml` upload=true 同時更新各語商店文字與截圖。

## 13. 八宅命卦（1.11.0，2026-12-14）
- 定位：與奇門宅盤（依時間起盤）並存、不取代。八宅只看出生年（立春為界）與性別，四吉四凶方位一輩子固定。
- 引擎 `lib/engine/bazhai.dart`（純 Dart）：`BaZhai.kuaOfYear`（男 (2−r) mod 9、女 (r+4) mod 9，r＝年%9；0→9；5 男寄坤 2、女寄艮 8）、`pillarYear`（年柱干支對回西元年，立春前算前一年）、`starsOf`／`palaceOf`（八方表，宮位＝洛書數）、`isEast`、`houseKua`（坐方宮位＝宅卦）、`matches`。測試 `test/engine/bazhai_test.dart`。
- 介面（`lib/features/bazhai/`）：「我」頁「我的命卦」（`BaZhaiPage`，peek 功能 id `bazhai`）；說明頁 `BaZhaiGuidePage` 三分頁「認識八宅｜選房子｜現有房子」；宅盤頂部「奇門｜八宅」切換（同一中心點、房間、平面圖，扇區改標八星，`bzSectorLabels`），可選自己或家人；羅盤「八宅圖層」開關（`qm_compass_bazhai`，`CompassDial.bazhai`，前方顯示星名）；家人盤每位家人可設性別（`FamilyMember.male`，JSON `g`）並從選單看命卦；課程第 18 課 `bazhai`（action type `bazhai`）。沒設性別一律提示先設定，不猜。
- 免費：命卦、東西四命、最佳方位（生氣）、八方表星名與等級、羅盤八宅圖層、命卦／東西四命說明與常見問題。訂閱（peekPremium＋PremiumLockCard，第一次完整體驗）：八方詳解（適合／不適合）、兩種用法擺設建議、宅盤八宅房間判讀、宅命相配、家人命卦。宅盤內八宅鎖定沿用宅盤的 `locked`。
- 內容：qimen-content `app/bazhai/<語言>.json`（16 語，結構見該資料夾 README；`test/meaning/bazhai_content_test.dart` 檢查）。Remote Config `qm_feature_bazhai`（預設開）。
- 商店：`tools/store/aso_listing_bazhai.py` 在居家風水段插入八宅一行，超過 4000 字的語言拿掉該段最後一行（搬家方位）。

## 每日 Play 數據報表（2026-12-18）
- `.github/workflows/play_stats.yml`＋`tools/store/play_stats.py`：每天台北 07:20、19:20 讀 Play 匯出報表（bucket `pubsite_prod_8659083744892126194`，服務帳戶 PLAY_SERVICE_ACCOUNT_JSON），四款 App 各國安裝、銷售訂單（月繳／年繳）、訂閱統計；各項含當天、本月、累計（報表最早月份 202609 起）。
- `.github/workflows/ga4_stats.yml`＋`tools/store/ga4_stats.py`（2026-12-24）：每週一台北 05:40 用同一服務帳戶讀 GA4（網站 LC Lab 的瀏覽、使用者、流量來源與 play_click 依 App／語言／來源；App 共用 Firebase 屬性 first_open 的首次來源，含 utm_source=website 與社群來源），寫到 qimen-content 分支 play-stats 的 `play-stats/ga4/`。服務帳戶要在 GA4 加為檢視者、GCP 專案要開 Analytics Admin／Data API；沒權限時 ga4/latest.json 會記錯誤與服務帳戶信箱。自訂參數 app／lang 要在 GA4 註冊成自訂維度才分得出，否則用 pagePath／linkUrl 備援。
- `tools/store/gsc_stats.py`（2026-12-28，同一個 ga4_stats.yml 執行）：讀 Search Console 近 7 天曝光、點擊（和前 7 天比）、熱門查詢／頁面，並用 URL Inspection API 逐頁檢查 sitemap 網址收錄，寫到 qimen-content 分支 play-stats 的 `play-stats/gsc/`。需在 Search Console 把服務帳戶加為使用者、GCP 專案啟用 Google Search Console API。
- 結果寫到私人 repo qimen-content 的 `play-stats` 分支：`play-stats/latest.md`、`latest.json`、`history/`。公開 repo 日誌不印數字。BUILDS_REPO_TOKEN 寫不進 lc-lab-hub，所以用 qimen-content。
- 銷售報表欄位是 `Package ID`、`Base Plan or Purchase Option ID`。Play 報表約落後 1–2 天。
- AdMob 廣告收入（2026-12-18 接上）：OAuth 用戶端「AdMob daily report」在 GCP 專案 learning-english-5ea8b（同意畫面 LC Lab Reports 已發布正式環境），Secrets ADMOB_CLIENT_ID／ADMOB_CLIENT_SECRET／ADMOB_REFRESH_TOKEN。報告列今天／昨天／本月／上月／累計（美元，依 App）。refresh token 失效時到 OAuth Playground 重新授權 admob.readonly 換新的。

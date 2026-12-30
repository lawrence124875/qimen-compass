import 'dart:async';

import 'package:flutter/material.dart';

import 'app/app.dart';
import 'app/app_refresh.dart';
import 'app/services.dart';
import 'app/settings/app_settings.dart';
import 'features/travel/travel_page.dart';
import 'core/admob/admob_ads.dart';
import 'core/firebase/firebase_feedback.dart';
import 'core/firebase/firebase_telemetry.dart';
import 'core/monetization/free_limits.dart';
import 'core/revenuecat/revenuecat_premium.dart';
import 'core/telemetry/cached_remote_flags.dart';
import 'core/telemetry/usage_sharing.dart';
import 'features/course/course.dart';
import 'features/family/family_store.dart';
import 'features/reminders/day_alert_reminder.dart';
import 'features/records/monthly_review_page.dart';
import 'features/reminders/monthly_review_reminder.dart';
import 'features/reminders/natal_alert_reminder.dart';
import 'features/reminders/house_month_reminder.dart';
import 'features/reminders/daily_reminder.dart';
import 'features/house/door_hours.dart';
import 'features/house/house_model.dart' show HouseStore;
import 'features/wear/wear_sync.dart';
import 'features/widget/home_widget_sync.dart';
import 'l10n/l10n.dart';
import 'features/travel/travel_reminders.dart';
import 'features/map/maps_link.dart';
import 'services/notifications.dart';

/// 功能 id（Remote Config `qm_feature_<id>`，預設開）。
const featureIds = ['compass', 'travel', 'divination', 'zeshi', 'house', 'records', 'course', 'map', 'destination', 'almanac', 'personal', 'synastry', 'move', 'facing', 'widget', 'family', 'alerts', 'wear', 'natal_report', 'personal_day', 'bazhai', 'annual_report', 'monthly_review'];

Future<void> main() async {
  final startup = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  // 啟動加速（各級 Android 機通用）：首頁不等 Firebase、不等網路。
  // - 遠端開關讀本機快取（上次 Remote Config 的值），Firebase 在背景初始化，統計事件先收著、好了再送。
  // - 訂閱狀態先用本機快取。只等本機設定檔，其餘都在首幀之後。
  final sharingStore = FileUsageSharingStore();
  final premiumFuture = RevenueCatPremium.init();
  final settingsFuture = AppSettings.instance.load();
  final flagsFuture = CachedRemoteFlags.load();
  final widgetLaunch = QimenHomeWidget.launchUri(); // 是不是點桌面小工具開的
  final sharing = await sharingStore.load();
  final sharingDecision = UsageSharing.decide(sharing); // null＝還不知道地區，先不蒐集
  final analytics = LateAnalytics();
  FirebaseTelemetry? telemetry;
  final telemetryFuture = FirebaseTelemetry.init(featureIds: featureIds, sharing: sharingDecision ?? false).then((t) {
    telemetry = t;
    // 地區未知時事件先留在記憶體，決定後才送（決定不蒐集就由 Firebase 丟掉）
    if (sharingDecision != null) analytics.inner = t.analytics;
    return t;
  });
  final usage = UsageSharing(
    initial: sharing,
    store: sharingStore,
    apply: (v) async {
      final t = telemetry ?? await telemetryFuture;
      await t.setSharing(v);
      analytics.inner = t.analytics;
    },
  );
  final flags = await flagsFuture;
  await settingsFuture;
  // 訂閱與廣告：訂閱戶不載入任何廣告；廣告同意表單在 runApp 之後才跑，不拖慢啟動。
  final limits = FreeLimits.from(flags.intValue);
  final premium = await premiumFuture;
  final ads = AdMobAds.create();
  var appStarted = false;
  void syncAds() {
    ads.enabled = !premium.isPremium.value;
    if (appStarted && ads.enabled) unawaited(ads.start());
  }

  Future<void> checkRegion() async => usage.regionChecked(await ads.consentRequired());

  premium.isPremium.addListener(syncAds);
  syncAds();
  // 課程解鎖、吉時推播則數跟訂閱狀態同步
  void syncPremium() {
    CourseAccess.premium.value = premium.isPremium.value;
    final cap = premium.isPremium.value ? 6 : limits.notifyPerDay;
    if (TravelReminders.maxPerDay != cap) {
      TravelReminders.maxPerDay = cap;
      unawaited(TravelReminders.reschedule());
    }
    final clash = premium.isPremium.value || limits.alertClashFree;
    if (DayAlertReminder.clashEnabled != clash) {
      DayAlertReminder.clashEnabled = clash;
      unawaited(DayAlertReminder.reschedule().catchError((_) {}));
    }
    if (NatalAlertReminder.premium != premium.isPremium.value) {
      NatalAlertReminder.premium = premium.isPremium.value;
      HouseMonthReminder.premium = premium.isPremium.value;
      DailyReminder.premium = premium.isPremium.value;
      unawaited(NatalAlertReminder.reschedule().catchError((_) {}));
      unawaited(HouseMonthReminder.reschedule().catchError((_) {}));
      unawaited(DailyReminder.reschedule().catchError((_) {}));
    }
    unawaited(_syncWear());
  }

  TravelReminders.maxPerDay = premium.isPremium.value ? 6 : limits.notifyPerDay;
  CourseAccess.premium.value = premium.isPremium.value;
  DayAlertReminder.clashEnabled = premium.isPremium.value || limits.alertClashFree;
  NatalAlertReminder.premium = premium.isPremium.value;
  HouseMonthReminder.premium = premium.isPremium.value;
  DailyReminder.premium = premium.isPremium.value;
  _wearLocked = () => limits.wearPremium && !premium.isPremium.value;
  _wearTimer = () => !limits.wearTravelPremium || premium.isPremium.value;
  premium.isPremium.addListener(syncPremium);
  HouseStore.onChanged = () => Future<void>.delayed(const Duration(milliseconds: 300), DoorHours.reschedule).catchError((_) {});
  // 家人改了：重排重要日提醒（沖生年那一行）
  FamilyStore.changed.addListener(() => DayAlertReminder.reschedule().catchError((_) {}));
  final services = Services.standard(
    analytics: analytics,
    flags: flags,
    premium: premium,
    ads: ads,
    limits: limits,
    usage: usage,
    feedback: const FirestoreFeedbackSender(),
  );
  Notifications.routes[TravelReminders.payload] = () => MaterialPageRoute(builder: (_) => const TravelPage());
  Notifications.routes[MonthlyReviewReminder.payload] = () => MaterialPageRoute(builder: (_) => const MonthlyReviewPage());
  if (services.featureEnabled('monthly_review')) MonthlyReviewReminder.store = services.records;
  // 紀錄增減：當月第一則存下後才排月初回顧提醒
  services.records.changes.addListener(() => MonthlyReviewReminder.reschedule().catchError((_) {}));
  // 通常早就回來了；最多等 200 ms，沒等到就照舊由 MainShell 之後處理
  await widgetLaunch.timeout(const Duration(milliseconds: 200), onTimeout: () => null);
  runApp(AppServices(services: services, child: const QimenApp()));
  AppRefresh.instance.start();
  SharedPlaceInbox.start(); // Android：從 Google 地圖分享地點進來
  final runAppMs = startup.elapsedMilliseconds;
  WidgetsBinding.instance.addPostFrameCallback((_) => Notifications.handleLaunch().catchError((_) {}));
  // 啟動加速：首頁畫出來之前什麼都不做；廣告 SDK（會載入 WebView）、推播重排、手錶同步
  // 都在首幀後再等一下、依序做，不跟首頁搶主執行緒。
  unawaited(() async {
    await WidgetsBinding.instance.endOfFrame;
    unawaited(analytics.log('qm_startup', {
      'run_app_ms': runAppMs,
      'first_frame_ms': startup.elapsedMilliseconds,
    }));
    await Future<void>.delayed(const Duration(seconds: 2));
    appStarted = true;
    // 統計預設依地區（歐洲先關）：訂閱戶也要查，只查地區、不跳表單
    unawaited(checkRegion());
    syncAds();
    AppSettings.instance.refreshGps().catchError((_) {});
    // 吉時推播、每日提醒：每次啟動重排未來 7 天（通知權限未允許時不排，啟動時也不請求）。
    await _refreshJobs();
    // 之後留在背景再回來、換日、改排盤設定或生日：重排推播、重新同步手錶（小工具由 MainShell 處理）
    AppRefresh.stale.addListener(() => unawaited(_refreshJobs()));
    // 廣告同意或初始化當時沒完成（例如沒網路）：回到 App 時再試
    AppRefresh.resumed.addListener(syncAds);
    AppRefresh.resumed.addListener(() {
      if (!usage.decided) unawaited(checkRegion());
    });
  }());
}

bool _refreshing = false, _refreshAgain = false;

/// 推播與手錶資料依序重算；執行中又收到要求時，做完再跑一次。
Future<void> _refreshJobs() async {
  if (_refreshing) {
    _refreshAgain = true;
    return;
  }
  _refreshing = true;
  do {
    _refreshAgain = false;
    for (final job in <Future<void> Function()>[
      TravelReminders.reschedule,
      DailyReminder.reschedule,
      DayAlertReminder.reschedule,
      NatalAlertReminder.reschedule,
      HouseMonthReminder.reschedule,
      MonthlyReviewReminder.reschedule,
      DoorHours.reschedule,
      _syncWear,
    ]) {
      try {
        await job();
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  } while (_refreshAgain);
  _refreshing = false;
}

bool Function() _wearLocked = () => false;
bool Function() _wearTimer = () => false;

/// 手錶羅盤：每次啟動、訂閱狀態改變時同步 3 天資料（沒有手錶或 Play 服務時什麼都不做）。
Future<void> _syncWear() async {
  try {
    await WearSync.sync(L10n.current, locked: _wearLocked(), timer: _wearTimer());
  } catch (_) {}
}

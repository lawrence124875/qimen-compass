import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemNavigator;
import 'package:home_widget/home_widget.dart';

import '../features/travel/travel_log.dart' show TravelRunning;
import '../features/travel/travel_page.dart';
import '../features/widget/home_widget_sync.dart';
import '../l10n/l10n.dart';
import '../shared/premium/ad_banner.dart';
import '../shared/premium/paywall_page.dart';
import '../services/rate_app.dart';
import '../shared/premium/trial_prompt.dart';
import '../features/travel/travel_reminders.dart' show TravelPrefs;
import '../services/notifications.dart';
import 'app_refresh.dart';
import 'compass_tab.dart';
import 'home_page.dart';
import 'now_page.dart';
import 'pages/me_page.dart';
import 'services.dart';
import 'settings/app_settings.dart';
import 'widgets/welcome.dart';

/// 底部 4 分頁：此刻／羅盤（羅盤⇄地圖）／盤面／我的（HANDOFF §12 UI 改版）。
/// 擇時、問事是此刻頁的大按鈕。此刻、盤面、我的切走後保留狀態；羅盤只在選到時建立（離開就停感測器）。
/// 羅盤可由 Remote Config `qm_feature_compass` 關閉（關閉時不顯示分頁）。
enum MainTab { now, compass, chart, me }

class MainShell extends StatefulWidget {
  const MainShell({super.key, this.initial = MainTab.now});

  final MainTab initial;

  /// 其他畫面（含推上去的頁面）切換分頁，例：課程按鈕開羅盤。呼叫前先 pop 回首頁。
  static final tabRequest = ValueNotifier<MainTab?>(null);

  static void select(MainTab tab) {
    tabRequest.value = null;
    tabRequest.value = tab;
  }

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late MainTab _tab = widget.initial;
  final _built = <MainTab>{};
  /// 每個分頁各用一個捲動控制器：IndexedStack 裡的清單若共用路由的 PrimaryScrollController，
  /// 實機上會互相干擾（「我的」滑到底後拉不回來，2026-12-07）。
  final _scroll = <MainTab, ScrollController>{};

  void _onRequest() {
    final t = MainShell.tabRequest.value;
    if (t != null) _select(t);
  }

  /// 點小工具冷啟動到出行訣：先不建首頁內容，第一個畫面直接是出行訣，之後才在底下補建首頁。
  late bool _holdHome = QimenHomeWidget.readyLaunchUri?.host == 'travel' && AppSettings.instance.guideSeen(WelcomeTour.id);

  void _releaseHome() {
    if (mounted && _holdHome) setState(() => _holdHome = false);
  }

  @override
  void initState() {
    super.initState();
    MainShell.tabRequest.addListener(_onRequest);
    final direct = _holdHome;
    if (direct) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (AppServices.of(context).featureEnabled('widget')) _openTravel(animate: false);
        Future<void>.delayed(const Duration(milliseconds: 600), _releaseHome);
      });
    }
    // 桌面小工具：每次開 App、訂閱狀態改變時重算 7 天；點小工具開對應頁面
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final firstOpen = !AppSettings.instance.guideSeen(WelcomeTour.id);
      await WelcomeTour.maybeShow(context); // 新手導覽（第一次開 App）
      if (firstOpen) await _askNotifyOnce();
      if (!mounted) return;
      final s = AppServices.of(context);
      if (s.featureEnabled('widget')) {
        _premium = s.premium.isPremium..addListener(_syncWidget);
        AppRefresh.stale.addListener(_syncWidget); // 換日、改設定或生日
        // 小工具要算 7 天資料：首頁畫好後再做，不拖慢啟動
        Future<void>.delayed(const Duration(seconds: 3), _syncWidget);
        if (!direct) QimenHomeWidget.launchUri().then(_onWidgetUri);
        _widgetSub = HomeWidget.widgetClicked.listen(_onWidgetUri, onError: (_) {});
      }
      TrialPrompt.maybeShow(context);
      RateApp.onLaunch();
    });
  }

  /// 看完新手導覽後請求一次通知權限（每日提醒、吉時推播預設開，沒允許就不會響）；之後不再主動問。
  Future<void> _askNotifyOnce() async {
    try {
      final p = await TravelPrefs.load();
      if (p.askedPermission) return;
      await p.setAskedPermission();
      if (await Notifications.requestPermission()) AppRefresh.instance.refreshSoon(); // 允許了就排推播
    } catch (_) {}
  }

  ValueListenable<bool>? _premium;
  StreamSubscription<Uri?>? _widgetSub;

  void _syncWidget() {
    if (mounted) QimenHomeWidget.sync(context.l10n, premium: AppServices.of(context).isPremium);
  }

  Route<void>? _travelRoute;

  void _openTravel({bool animate = true}) {
    // 小工具連點：出行訣已開著就回到那一頁，不再疊新頁（2026-12-09 使用者回報）
    final nav = Navigator.of(context);
    final open = _travelRoute;
    if (open != null && open.isActive) {
      if (!TravelRunning.active) nav.popUntil((r) => r == open); // 計時中就留在計時頁
    } else {
      final r = animate
          ? MaterialPageRoute<void>(builder: (_) => const TravelPage())
          : _InstantRoute<void>(builder: (_) => const TravelPage());
      _travelRoute = r;
      nav.push(r);
    }
  }

  void _onWidgetUri(Uri? u) {
    if (!mounted || u == null) return;
    switch (u.host) {
      case 'travel':
        _openTravel();
      case 'paywall':
        openPaywall(context, source: 'widget');
      case 'me':
        _select(MainTab.me);
    }
  }

  @override
  void dispose() {
    MainShell.tabRequest.removeListener(_onRequest);
    _premium?.removeListener(_syncWidget);
    AppRefresh.stale.removeListener(_syncWidget);
    for (final c in _scroll.values) {
      c.dispose();
    }
    _widgetSub?.cancel();
    super.dispose();
  }

  List<MainTab> _tabs(BuildContext context) {
    final s = AppServices.of(context);
    return [
      MainTab.now,
      if (s.featureEnabled('compass')) MainTab.compass,
      MainTab.chart,
      MainTab.me,
    ];
  }

  void _select(MainTab t) {
    if (t == _tab) return;
    setState(() => _tab = t);
  }

  Widget _page(MainTab t) => switch (t) {
        MainTab.now => const NowPage(),
        MainTab.compass => const CompassTab(),
        MainTab.chart => const HomePage(),
        MainTab.me => const MePage(),
      };

  /// Android 返回鍵（封閉測試回饋）：不在「此刻」先回「此刻」；在「此刻」問是否離開。
  Future<void> _onBack() async {
    if (_tab != MainTab.now) {
      _select(MainTab.now);
      return;
    }
    final l = context.l10n;
    final exit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.exitTitle),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l.exitNo)),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l.exitYes)),
        ],
      ),
    );
    if (exit == true) SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final tabs = _tabs(context);
    if (!tabs.contains(_tab)) _tab = MainTab.now;
    // 只留底色（跟啟動畫面同色），出行訣馬上蓋上來
    if (_holdHome) return const Scaffold(body: SizedBox.expand());
    _built.add(_tab);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
      body: IndexedStack(
        index: tabs.indexOf(_tab),
        children: [
          for (final t in tabs)
            // 羅盤離開就拆掉（停止磁力計、陀螺儀）；其他分頁建立後保留
            if (t == _tab || (t != MainTab.compass && _built.contains(t)))
              PrimaryScrollController(controller: _scroll.putIfAbsent(t, ScrollController.new), child: _page(t))
            else const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
        // 導覽列高度由下方 NavigationBar 留，廣告自己的 SafeArea 不再重複留一次
        MediaQuery.removePadding(context: context, removeBottom: true, child: const AdBanner()),
        NavigationBar(
          selectedIndex: tabs.indexOf(_tab),
          onDestinationSelected: (i) => _select(tabs[i]),
          destinations: [
            for (final t in tabs)
              switch (t) {
                MainTab.now => NavigationDestination(icon: const Icon(Icons.wb_sunny_outlined), selectedIcon: const Icon(Icons.wb_sunny), label: l.tabNow),
                MainTab.compass => NavigationDestination(icon: const Icon(Icons.explore_outlined), selectedIcon: const Icon(Icons.explore), label: l.tabCompass),
                MainTab.chart => NavigationDestination(icon: const Icon(Icons.grid_view_outlined), selectedIcon: const Icon(Icons.grid_view_rounded), label: l.tabChart),
                MainTab.me => NavigationDestination(icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: l.tabMe),
              },
          ],
        ),
      ]),
    ),
    );
  }
}

/// 進場不播動畫（冷啟動直接顯示用），返回時照常。
class _InstantRoute<T> extends MaterialPageRoute<T> {
  _InstantRoute({required super.builder});

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 300);
}

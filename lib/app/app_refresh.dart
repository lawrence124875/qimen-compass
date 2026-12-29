import 'dart:async';

import 'package:flutter/widgets.dart';

import '../features/personal/profile.dart';
import '../services/notifications.dart';
import 'settings/app_settings.dart';

/// App 留在背景再回來、換日、改排盤設定或生日之後，讓畫面與背景資料（推播、小工具、手錶）重算。
///
/// - [resumed]：每次回到前景 +1，畫面用來檢查有沒有換時辰、換日（很輕，可以每次做）。
/// - [stale]：背景資料該重算時 +1（推播 7 天、小工具 7 天、手錶 36 時辰）。計算較重，所以只在換日、
///   距上次 6 小時以上、換時區、通知權限剛打開、或設定／生日改變時才觸發，並晚一點再做，不跟畫面搶。
class AppRefresh with WidgetsBindingObserver {
  AppRefresh._();

  static final instance = AppRefresh._();
  static final resumed = ValueNotifier<int>(0);
  static final stale = ValueNotifier<int>(0);

  static const interval = Duration(hours: 6);

  bool _started = false;
  Timer? _timer;
  DateTime _last = DateTime.now();
  Duration _zone = DateTime.now().timeZoneOffset;
  String _chartKey = '';
  bool? _allowed;

  /// 啟動時呼叫一次（第一次的重算由啟動流程自己做）。
  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _chartKey = AppSettings.instance.chartKey;
    AppSettings.instance.addListener(_onSettings);
    Profile.changed.addListener(_schedule);
    // 通知外掛初始化不跟第一個畫面搶
    Future<void>.delayed(const Duration(seconds: 3), _checkPermission);
  }

  /// 剛允許通知等情況：排一次重算。
  void refreshSoon() => _schedule();

  void _onSettings() {
    final k = AppSettings.instance.chartKey; // 外觀等無關設定不重算
    if (k == _chartKey) return;
    _chartKey = k;
    _schedule();
  }

  /// 連續改幾個設定只重算一次。
  void _schedule() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 2), () {
      _last = DateTime.now();
      stale.value++;
    });
  }

  /// 是否該重算背景資料。純函式，可測試。
  static bool due({required DateTime last, required DateTime now}) =>
      now.year != last.year ||
      now.month != last.month ||
      now.day != last.day ||
      now.isBefore(last) ||
      now.difference(last) >= interval;

  /// 換日或超過 6 小時就排一次重算（回到前景、此刻頁計時器呼叫）。
  void check() {
    if (_started && due(last: _last, now: DateTime.now())) _schedule();
  }

  Future<void> _checkPermission() async {
    try {
      final on = await Notifications.enabled();
      if (_allowed == false && on) _schedule(); // 剛在系統設定打開通知
      _allowed = on;
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final zone = DateTime.now().timeZoneOffset;
    if (zone != _zone) {
      _zone = zone; // 出國換時區
      AppSettings.zone.reset();
      _schedule();
    }
    resumed.value++;
    check();
    unawaited(_checkPermission());
  }
}

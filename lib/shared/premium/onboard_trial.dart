import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/services.dart';
import 'paywall_page.dart';
import 'trial_prompt.dart';

/// 新手免費試用提示（1.11.1）：免費版第一次用完主要功能（出行訣第一次開始、
/// 任一 peek 功能或「我的」訂閱功能第一次完整體驗）後，**離開結果頁回到上一頁時**跳一次，一輩子一次。
/// 不在過場插頁（[pauseBeforeResult]）或結果頁上面跳。
///
/// 做法：閘門呼叫 [arm] → 下一個推上去的頁面（過場插頁被 removeRoute 時不算）當成結果頁 →
/// 結果頁 pop 後等轉場結束、最上層是一般頁面才顯示（中間開了面板就等下一次 pop）。
/// 只存在記憶體：結果頁上直接關 App 就不跳，第 3、7 天的提示照常當備援。
///
/// 與第 3、7 天提示（[TrialPrompt]）的規則：
/// - 新手提示顯示過 → 第 1 個天數（預設第 3 天）不再提示，第 2 個（預設第 7 天）照常。
/// - 天數提示已顯示過（第一次使用晚於第 3 天）→ 不再跳新手提示。
/// Remote Config `qm_onboard_trial`（預設 1，0＝關）。統計 `qm_onboard_trial`（action：shown／tap／dismiss）。
class OnboardTrial {
  OnboardTrial._();

  static const kShown = 'qm_onboard_trial_shown';

  /// 是否要在這次第一次使用後準備跳提示。純函式，可測試。
  static bool shouldArm({
    required bool enabled,
    required bool premium,
    required bool shownBefore,
    required List<int> dayPromptsShown,
  }) =>
      enabled && !premium && !shownBefore && dayPromptsShown.isEmpty;

  static final observer = _OnboardTrialObserver();

  static bool _armed = false;
  static String _from = '';

  /// 閘門在「第一次完整結果」要推上結果頁之前呼叫。不拋例外。
  static Future<void> arm(Services s, {required String from}) async {
    if (_armed || !s.limits.onboardTrial || s.isPremium) return;
    try {
      final p = await SharedPreferences.getInstance();
      final ok = shouldArm(
        enabled: s.limits.onboardTrial,
        premium: s.isPremium,
        shownBefore: p.getBool(kShown) ?? false,
        dayPromptsShown: TrialPrompt.shownDays(p),
      );
      if (!ok) return;
      _armed = true;
      _from = from;
      observer._result = null;
    } catch (_) {}
  }

  /// 結果頁在 [arm] 之前就已經開著（出行訣：進頁後按「開始」才扣次數）：直接把它當成結果頁。
  static void adopt(Route<dynamic>? route) {
    if (_armed && route != null) observer._result = route;
  }

  static Future<void> _show(BuildContext context) async {
    final s = AppServices.of(context);
    if (s.isPremium || !s.limits.onboardTrial) return;
    final p = await SharedPreferences.getInstance();
    if (p.getBool(kShown) ?? false) return;
    await p.setBool(kShown, true); // 先記下：一輩子只跳一次
    if (!context.mounted) return;
    s.analytics.log('qm_onboard_trial', {'action': 'shown', 'from': _from});
    final go = await TrialPrompt.showSheet(context);
    s.analytics.log('qm_onboard_trial', {'action': go == true ? 'tap' : 'dismiss', 'from': _from});
    if (go == true && context.mounted) await openPaywall(context, source: 'onboard_trial');
  }

  /// 測試用：清掉記憶體狀態。
  @visibleForTesting
  static void reset() {
    _armed = false;
    _from = '';
    observer._result = null;
    observer._top = null;
    observer._returned = false;
    observer._showing = false;
  }
}

class _OnboardTrialObserver extends NavigatorObserver {
  Route<dynamic>? _top;
  Route<dynamic>? _result;
  bool _returned = false;
  bool _showing = false;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _top = route;
    if (OnboardTrial._armed && _result == null && route is PageRoute) _result = route;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _top = previousRoute;
    if (route == _result) {
      _result = null;
      OnboardTrial._armed = false;
      _returned = true;
    }
    if (_returned) _schedule();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route == _top) _top = previousRoute;
    // 過場插頁（pauseBeforeResult）用 removeRoute 拿掉：不算結果頁，等下一個推上來的頁面
    if (route == _result) _result = null;
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute == _top) _top = newRoute;
    if (oldRoute == _result) _result = newRoute;
  }

  void _schedule() {
    if (_showing) return;
    Timer(const Duration(milliseconds: 500), _tryShow);
  }

  Future<void> _tryShow() async {
    final top = _top;
    if (!_returned || _showing || top is! PageRoute || !top.isCurrent) return; // 上面還有面板或對話框：等下一次 pop
    final context = top.subtreeContext ?? navigator?.context;
    if (context == null || !context.mounted) return;
    _returned = false;
    _showing = true;
    try {
      await OnboardTrial._show(context);
    } catch (_) {
    } finally {
      _showing = false;
    }
  }
}

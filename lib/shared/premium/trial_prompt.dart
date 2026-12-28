import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/services.dart';
import '../../l10n/l10n.dart';
import 'onboard_trial.dart';
import 'paywall_page.dart';
import '../widgets/qm_sheet.dart';

/// 免費試用提示：安裝後第 N 天（Remote Config `qm_trial_prompt_day1/2`，預設 3、7）各提示一次。
/// 年訂方案在 Play 已設 7 天免費試用，按鈕直接開訂閱頁。
/// 新手提示（[OnboardTrial]，第一次用完功能後）顯示過的話，第 1 個天數跳過、第 2 個照常。
class TrialPrompt {
  TrialPrompt._();

  static const _kInstall = 'qm_install_date';
  static const _kShown = 'qm_trial_prompt_shown';

  /// 該顯示第幾天的提示（沒有就 null）。純函式，可測試。
  /// [onboardShown]：新手提示已顯示過 → 跳過 [days] 的第一個（預設第 3 天），其餘照常。
  static int? due({
    required int daysSinceInstall,
    required List<int> days,
    required List<int> shown,
    bool onboardShown = false,
  }) {
    int? hit;
    for (var i = 0; i < days.length; i++) {
      final d = days[i];
      if (onboardShown && i == 0) continue;
      if (d > 0 && daysSinceInstall >= d && !shown.contains(d)) hit = d;
    }
    return hit;
  }

  /// 已顯示過的天數提示。
  static List<int> shownDays(SharedPreferences p) =>
      [for (final x in p.getStringList(_kShown) ?? const <String>[]) int.tryParse(x) ?? 0];

  static Future<void> maybeShow(BuildContext context) async {
    final s = AppServices.of(context);
    if (s.isPremium) return;
    final SharedPreferences p;
    try {
      p = await SharedPreferences.getInstance();
    } catch (_) {
      return;
    }
    final now = DateTime.now();
    final installMs = p.getInt(_kInstall);
    if (installMs == null) {
      await p.setInt(_kInstall, now.millisecondsSinceEpoch);
      return;
    }
    final days = now.difference(DateTime.fromMillisecondsSinceEpoch(installMs)).inDays;
    final shown = shownDays(p);
    final d = due(
      daysSinceInstall: days,
      days: [s.limits.trialPromptDay1, s.limits.trialPromptDay2],
      shown: shown,
      onboardShown: p.getBool(OnboardTrial.kShown) ?? false,
    );
    if (d == null || !context.mounted) return;
    // 一次補上所有已過的天數，避免隔天又跳
    final all = {...shown, for (final x in [s.limits.trialPromptDay1, s.limits.trialPromptDay2]) if (x > 0 && days >= x) x};
    await p.setStringList(_kShown, [for (final x in all) '$x']);
    s.analytics.log('qm_trial_prompt', {'day': d});
    final go = await showSheet(context);
    if (go == true && context.mounted) await openPaywall(context, source: 'trial_day$d');
  }

  /// 試用提示面板（天數提示與新手提示共用）：主按鈕回傳 true。
  static Future<bool?> showSheet(BuildContext context) {
    final l = context.l10n;
    return showQmSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(l.trialPromptTitle, style: Theme.of(sheet).textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text(l.trialPromptBody),
            const SizedBox(height: 20),
            FilledButton(onPressed: () => Navigator.pop(sheet, true), child: Text(l.trialPromptStart)),
            TextButton(onPressed: () => Navigator.pop(sheet, false), child: Text(l.trialPromptLater)),
          ]),
        ),
      ),
    );
  }
}

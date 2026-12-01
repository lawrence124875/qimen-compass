import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/links.dart';

/// 為 App 評分（封閉測試回饋，2026-12）。只在 Android 的 Play 版（iOS 尚未上架、私人版不在 Play）。
/// - 設定頁按鈕：開 Play 商店頁（Google 建議按鈕不要用 requestReview，額度用完時會沒反應）。
/// - 自動邀請：用過 [_minDays] 個不同天、安裝滿 7 天後，開 App 時以 In-App Review API 請求一次；之後間隔 120 天。
class RateApp {
  RateApp._();

  static const _personal = bool.fromEnvironment('FORCE_PREMIUM');
  static bool get available => Platform.isAndroid && !_personal;

  static const _kDays = 'qm_rate_days';
  static const _kLast = 'qm_rate_last';
  static const _kInstall = 'qm_install_date';
  static const _minDays = 5;

  static Future<void> openStore() async {
    try {
      if (await launchUrl(Uri.parse('market://details?id=com.lclab.qimen'), mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // 沒有 Play 商店 App 時改開網頁
    }
    await launchUrl(Uri.parse(storeUrl), mode: LaunchMode.externalApplication);
  }

  /// 純函式，可測試：是否該請求評分。
  static bool due({required int usedDays, required int daysSinceInstall, required int? daysSinceLast}) =>
      usedDays >= _minDays && daysSinceInstall >= 7 && (daysSinceLast == null || daysSinceLast >= 120);

  /// 每次開 App 呼叫：記錄使用天數，條件到了就請求評分。
  static Future<void> onLaunch() async {
    if (!available || kDebugMode) return;
    try {
      final p = await SharedPreferences.getInstance();
      final now = DateTime.now();
      final today = '${now.year}-${now.month}-${now.day}';
      final days = p.getStringList(_kDays) ?? <String>[];
      if (!days.contains(today)) {
        days.add(today);
        await p.setStringList(_kDays, days.length > 30 ? days.sublist(days.length - 30) : days);
      }
      final install = p.getInt(_kInstall);
      final last = p.getInt(_kLast);
      int since(int ms) => now.difference(DateTime.fromMillisecondsSinceEpoch(ms)).inDays;
      if (install == null ||
          !due(usedDays: days.length, daysSinceInstall: since(install), daysSinceLast: last == null ? null : since(last))) {
        return;
      }
      final r = InAppReview.instance;
      if (!await r.isAvailable()) return;
      await p.setInt(_kLast, now.millisecondsSinceEpoch);
      await r.requestReview();
    } catch (_) {
      // 評分邀請失敗不影響使用。
    }
  }
}

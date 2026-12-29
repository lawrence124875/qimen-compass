import 'package:shared_preferences/shared_preferences.dart';

import '../../core/records/record_store.dart';
import '../../l10n/l10n.dart';
import '../../services/notifications.dart';

/// 每月應驗回顧提醒：每月 1 日 20:00 提醒回顧上個月，那個月有紀錄才發。
/// 只排下一次（id 1330）；App 啟動、換日、紀錄增減時重排。開關在回顧頁（預設開）。
/// 內文不放使用者寫的事由（鎖定畫面看得到）。
class MonthlyReviewReminder {
  MonthlyReviewReminder._();

  static const idFrom = 1330, idTo = 1330;
  static const channelId = 'qm_monthly_review';
  static const payload = 'monthly_review';
  static const hour = 20;
  static const _kOn = 'qm_monthly_review_on';

  /// main 啟動時設定。
  static RecordStore? store;

  static Future<bool> enabled() async => (await SharedPreferences.getInstance()).getBool(_kOn) ?? true;

  static Future<void> set(bool on) async {
    await (await SharedPreferences.getInstance()).setBool(_kOn, on);
    if (on && !await Notifications.enabled()) await Notifications.requestPermission();
    await reschedule();
  }

  /// 下一次提醒的時刻（1 日 20:00 前算當天）。
  static DateTime nextAt(DateTime now) {
    final t = DateTime(now.year, now.month, 1, hour);
    return t.isAfter(now) ? t : DateTime(now.year, now.month + 1, 1, hour);
  }

  /// 該次提醒要回顧的月份（前一個月）有沒有紀錄。
  static bool hasRecords(List<QimenRecord> all, DateTime at) {
    final m = DateTime(at.year, at.month - 1);
    return all.any((r) => r.createdAt.year == m.year && r.createdAt.month == m.month);
  }

  static Future<void> reschedule() async {
    await Notifications.cancelRange(idFrom, idTo);
    final s = store;
    if (s == null || !await enabled() || !await Notifications.enabled()) return;
    final at = nextAt(DateTime.now());
    if (!hasRecords(await s.all(), at)) return;
    final l = L10n.current;
    await Notifications.schedule(
      id: idFrom,
      title: l.reviewRemindTitle,
      body: l.reviewRemindBody,
      atUtc: at.toUtc(),
      channelId: channelId,
      channelName: l.reviewTitle,
      payload: payload,
    );
  }
}

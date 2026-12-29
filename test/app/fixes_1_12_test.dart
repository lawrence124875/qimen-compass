import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/app/app_refresh.dart';
import 'package:qimen_compass/app/settings/app_settings.dart';
import 'package:qimen_compass/compass/building_facing.dart';
import 'package:qimen_compass/core/records/record_store.dart';
import 'package:qimen_compass/engine/engine.dart';
import 'package:qimen_compass/features/calendar/add_to_calendar.dart';
import 'package:qimen_compass/features/family/family_store.dart';
import 'package:qimen_compass/features/house/door_hours.dart';
import 'package:qimen_compass/features/house/house_model.dart';
import 'package:qimen_compass/features/personal/profile.dart';
import 'package:qimen_compass/features/records/personal_backup.dart';
import 'package:qimen_compass/features/records/record_actions.dart';
import 'package:qimen_compass/features/reminders/daily_reminder.dart';
import 'package:qimen_compass/features/reminders/day_alert_reminder.dart';
import 'package:qimen_compass/features/reminders/house_month_reminder.dart';
import 'package:qimen_compass/features/reminders/monthly_review_reminder.dart';
import 'package:qimen_compass/features/reminders/natal_alert_reminder.dart';
import 'package:qimen_compass/features/travel/travel_log.dart';
import 'package:qimen_compass/features/travel/travel_reminders.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 全面檢查 11 項修正（1.12.0）。
void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.instance.load();
  });

  test('各推播的 id 範圍不重疊（重疊會在重排時互相清掉）', () {
    final ranges = <(int, int)>[
      (TravelReminders.dailyFrom, TravelReminders.dailyTo),
      (TravelReminders.slotReminderFrom, TravelReminders.slotReminderTo),
      (TravelReminders.sessionEnd, TravelReminders.sessionEnd),
      (DailyReminder.idFrom, DailyReminder.idTo),
      (RecordReminders.idFrom, RecordReminders.idTo),
      (DayAlertReminder.idFrom, DayAlertReminder.idTo),
      (NatalAlertReminder.idFrom, NatalAlertReminder.idTo),
      (HouseMonthReminder.idFrom, HouseMonthReminder.idTo),
      (DoorHours.idFrom, DoorHours.idTo),
      (MonthlyReviewReminder.idFrom, MonthlyReviewReminder.idTo),
      (SlotReminders.idFrom, SlotReminders.idTo),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    for (var i = 1; i < ranges.length; i++) {
      expect(ranges[i].$1, greaterThan(ranges[i - 1].$2), reason: '${ranges[i - 1]} 與 ${ranges[i]} 重疊');
    }
  });

  test('紀錄提醒：id 被佔用時找下一個，尾端繞回開頭', () {
    expect(RecordReminders.freeId(1105, {}), 1105);
    expect(RecordReminders.freeId(1105, {1105, 1106}), 1107);
    expect(RecordReminders.freeId(1199, {1199}), 1100);
  });

  test('背景資料重算時機：同一天 6 小時內不重算', () {
    final last = DateTime(2026, 12, 29, 9);
    expect(AppRefresh.due(last: last, now: DateTime(2026, 12, 29, 10)), isFalse);
    expect(AppRefresh.due(last: last, now: DateTime(2026, 12, 29, 15)), isTrue);
    expect(AppRefresh.due(last: DateTime(2026, 12, 29, 23, 59), now: DateTime(2026, 12, 30, 0, 1)), isTrue);
  });

  test('夏令時間開關：預設扣除、可關閉、真太陽時不顯示', () {
    final old = AppSettings.zone;
    addTearDown(() => AppSettings.zone = old);
    AppSettings.zone = ZoneClock((t) => Duration(hours: t.month >= 4 && t.month <= 10 ? 2 : 1));
    final s = AppSettings.instance;
    final july = DateTime.utc(2026, 7, 1, 13, 30);
    expect(s.timeSettingsAt(july).utcOffset, const Duration(hours: 1));
    expect(s.dstDeductedAt(july), isTrue);
    expect(s.dstDeductedAt(DateTime.utc(2026, 1, 15)), isFalse);
    final key = s.chartKey;
    s.dstDeduct = false;
    expect(s.chartKey, isNot(key));
    expect(s.timeSettingsAt(july).utcOffset, const Duration(hours: 2));
    expect(s.dstDeductedAt(july), isFalse);
    s.dstDeduct = true;
    s.solarCityIndex = 0;
    expect(s.dstDeductedAt(july), isFalse);
    s.solarCityIndex = -1;
  });

  test('紀錄保留當時的排盤依據；舊紀錄照手機鐘面', () {
    final old = AppSettings.zone;
    addTearDown(() => AppSettings.zone = old);
    AppSettings.zone = ZoneClock((t) => Duration(hours: t.month >= 4 && t.month <= 10 ? 2 : 1));
    final s = AppSettings.instance;
    final t = DateTime.utc(2026, 7, 1, 13, 30);
    final basis = s.basisAt(t);
    s.juMethod = JuMethod.zhiRun;
    final (ts, m) = s.fromBasis(basis, t);
    expect(m, JuMethod.chaiBu);
    expect(ts.utcOffset, const Duration(hours: 1));
    expect(s.fromBasis(null, t).$1.utcOffset, const Duration(hours: 2));
    s.juMethod = JuMethod.chaiBu;
  });

  test('改生日會通知', () async {
    final before = Profile.changed.value;
    await Profile(birthDate: DateTime(1990, 5, 6)).save();
    expect(Profile.changed.value, before + 1);
  });

  test('出行訣中斷：時間到才補記，只補一次', () async {
    final end = DateTime(2026, 12, 29, 10);
    await TravelRunning.start(
        TravelRecord(at: end, mode: 'walk', minutes: 15, steps: 0, door: Door.kai, palace: 6, event: TravelEvent.general));
    await TravelRunning.recover(end.add(const Duration(minutes: 1))); // 計時頁還開著：不補
    expect(await TravelLog.load(), isEmpty);
    TravelRunning.active = false; // App 被關掉後重開
    await TravelRunning.recover(end.subtract(const Duration(minutes: 1)));
    expect(await TravelLog.load(), isEmpty);
    await TravelRunning.recover(end.add(const Duration(minutes: 1)));
    await TravelRunning.recover(end.add(const Duration(minutes: 2)));
    expect(await TravelLog.load(), hasLength(1));
  });

  test('備份含生日、家人、宅盤（連照片）、建築座向；還原不覆蓋已有資料', () async {
    final dir = await Directory.systemTemp.createTemp('qm');
    addTearDown(() => dir.delete(recursive: true));
    final photo = File('${dir.path}/a.jpg')..writeAsBytesSync([1, 2, 3]);
    await Profile(birthDate: DateTime(1990, 5, 6), birthMinutes: 90, male: true).save();
    await FamilyStore.save([FamilyMember(id: 'f1', name: '媽', birthDate: DateTime(1960, 1, 2))]);
    await HouseStore.save(House(id: 'h1', name: '家', facing: 180, plan: FloorPlan(imagePath: photo.path, imageW: 10, imageH: 10)));
    await BuildingStore.save([const BuildingFacing(id: 'b1', name: '大樓', wall: 12)]);
    await BuildingStore.bindHouse('h1', 'b1');
    final text = RecordBackup.encode(const [], DateTime(2026, 12, 29), personal: await PersonalBackup.collect());
    expect(text, isNot(contains(photo.path)));

    // 新手機
    SharedPreferences.setMockInitialValues({});
    final personal = RecordBackup.personalOf(text);
    expect(await PersonalBackup.restore(personal, directory: () async => dir), isTrue);
    final p = (await Profile.load())!;
    expect((p.birthDate, p.birthMinutes, p.male), (DateTime(1990, 5, 6), 90, true));
    expect((await FamilyStore.load()).single.name, '媽');
    final h = (await HouseStore.all()).single;
    expect(h.facing, 180);
    expect(File(h.plan!.imagePath!).readAsBytesSync(), [1, 2, 3]);
    expect(await BuildingStore.buildingOfHouse('h1'), 'b1');
    // 再還原一次：沒有新資料；已改過的生日不被蓋掉
    await Profile(birthDate: DateTime(2000)).save();
    expect(await PersonalBackup.restore(personal, directory: () async => dir), isFalse);
    expect((await Profile.load())!.birthDate, DateTime(2000));
    // 舊版備份沒有 personal
    expect(RecordBackup.personalOf('{"format":"qimen-records","records":[]}'), isEmpty);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/engine/engine.dart';

/// 夏令時間（HANDOFF §12）：CI 時區是 UTC，用德國規則（+1／夏令 +2，3 月與 10 月最後一個星期日 01:00 UTC 換）模擬。
Duration berlin(DateTime t) {
  DateTime lastSunday(int m) {
    var d = DateTime.utc(t.year, m, 31, 1);
    while (d.weekday != DateTime.sunday) {
      d = d.subtract(const Duration(days: 1));
    }
    return d;
  }

  final dst = !t.isBefore(lastSunday(3)) && t.isBefore(lastSunday(10));
  return Duration(hours: dst ? 2 : 1);
}

void main() {
  final zone = ZoneClock(berlin);
  TimeSettings deduct() => TimeSettings(utcOffset: const Duration(hours: 1), offsetAt: zone.standard, wallOffsetAt: zone.wall);
  TimeSettings keep(DateTime t) => TimeSettings(utcOffset: berlin(t), offsetAt: zone.wall, wallOffsetAt: zone.wall);

  test('推出標準時差：夏令扣 1 小時、冬天不變', () {
    expect(zone.isDst(DateTime.utc(2026, 7, 1, 13, 30)), isTrue);
    expect(zone.standard(DateTime.utc(2026, 7, 1)), const Duration(hours: 1));
    expect(zone.isDst(DateTime.utc(2026, 1, 15)), isFalse);
    // 全年每一天都推得出 +1
    for (var i = 0; i < 365; i++) {
      expect(zone.standard(DateTime.utc(2026, 1, 1, 12).add(Duration(days: i))), const Duration(hours: 1));
    }
  });

  test('南半球夏令時間跨年、時區永久改變不算夏令', () {
    final south = ZoneClock((t) => Duration(hours: t.month >= 10 || t.month < 4 ? 11 : 10));
    expect(south.standard(DateTime.utc(2026, 1, 10)), const Duration(hours: 10));
    expect(south.isDst(DateTime.utc(2026, 7, 10)), isFalse);
    final sg = ZoneClock((t) => t.isBefore(DateTime.utc(1982)) ? const Duration(hours: 7, minutes: 30) : const Duration(hours: 8));
    expect(sg.isDst(DateTime.utc(1982, 1, 20)), isFalse);
    expect(sg.isDst(DateTime.utc(1981, 12, 20)), isFalse);
  });

  test('德國鐘面 15:30（夏令）：扣除後是未時，不扣是申時', () {
    final t = DateTime.utc(2026, 7, 1, 13, 30);
    const cal = CalendarService();
    expect(cal.momentAt(t, deduct()).hour.branch, 7); // 未
    expect(cal.momentAt(t, keep(t)).hour.branch, 8); // 申
    expect(cal.wallTime(t, deduct()).hour, 15);
  });

  test('擇時跨換時間日：每個時辰都對齊鐘面奇數點，不再差 1 小時', () {
    for (final from in [DateTime.utc(2026, 3, 27, 9), DateTime.utc(2026, 10, 23, 9)]) {
      final s = keep(from);
      final slots = const ChuXingPlanner().plan(from, TravelEvent.general, settings: s, count: 60);
      for (var i = 0; i < slots.length; i++) {
        final x = slots[i];
        if (i > 0) expect(x.startUtc, slots[i - 1].endUtc);
        expect(const CalendarService().clockTime(x.endUtc, s).hour.isOdd, isTrue, reason: '${x.endUtc}');
        final len = x.endUtc.difference(x.startUtc).inHours;
        expect(len, inInclusiveRange(1, 3));
        expect(x.hour.branch, (const CalendarService().clockTime(x.startUtc, s).hour + 1) ~/ 2 % 12);
      }
      // 扣除夏令時間時，每個時辰固定兩小時
      for (final x in const ChuXingPlanner().plan(from, TravelEvent.general, settings: deduct(), count: 60)) {
        expect(x.endUtc.difference(x.startUtc), const Duration(hours: 2));
      }
    }
  });

  test('時段與「當天」用鐘面時間；扣除只影響排盤', () {
    final from = DateTime.utc(2026, 6, 30, 22); // 當地 7/1 00:00
    final s = deduct();
    expect(s.dayStartUtc(2026, 7, 1), from);
    final all = const ZeShiPlanner().scan(from, ZeShiEvent.contract, days: 1, fromHour: 9, toHour: 18, settings: s);
    expect(all.map((x) => const CalendarService().wallTime(x.startUtc, s).hour), [10, 12, 14, 16]);
    // 黃曆從子時開始
    expect(DailyAlmanac.of(DateTime(2026, 7, 1), settings: s).slots.first.hour.branch, 0);
    expect(DailyAlmanac.of(DateTime(2026, 7, 1), settings: s).day, DailyAlmanac.of(DateTime(2026, 7, 1), settings: keep(from)).day);
    // 換時間日（25 小時）前後的日界
    final k = keep(from);
    expect(k.dayStartUtc(2026, 10, 26).difference(k.dayStartUtc(2026, 10, 25)), const Duration(hours: 25));
    expect(k.dayStartUtc(2026, 3, 30).difference(k.dayStartUtc(2026, 3, 29)), const Duration(hours: 23));
  });
}

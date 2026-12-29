import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/engine/engine.dart';

void main() {
  const s = TimeSettings(utcOffset: Duration(hours: 8));
  const e = AnnualReportEngine();
  final birth = DateTime.utc(1990, 5, 20, 2);

  test('以立春換年；立春前 60 天起預設看新的一年', () {
    expect(e.liChun(2027).toUtc().month, 2);
    expect(e.yearOf(DateTime.utc(2027, 2, 1)), 2026);
    expect(e.yearOf(DateTime.utc(2027, 2, 6)), 2027);
    expect(e.defaultYear(DateTime.utc(2026, 11, 20)), 2026);
    expect(e.defaultYear(DateTime.utc(2026, 12, 29)), 2027);
    expect(e.defaultYear(DateTime.utc(2027, 6, 1)), 2027);
  });

  test('此刻頁入口卡只在立春前後出現', () {
    expect(e.seasonYear(DateTime.utc(2026, 12, 1)), isNull);
    expect(e.seasonYear(DateTime.utc(2027, 1, 10)), 2027);
    expect(e.seasonYear(DateTime.utc(2027, 2, 20)), 2027);
    expect(e.seasonYear(DateTime.utc(2027, 3, 15)), isNull);
    expect(e.seasonYear(DateTime.utc(2027, 10, 1)), isNull);
  });

  test('12 個月從立春接到明年立春、月柱連續，等級與流年流月一致', () {
    for (final year in [2026, 2027, 2028]) {
      final r = e.build(birth, year, male: true, settingsAt: (_) => s)!;
      expect(r.months, hasLength(12));
      expect(r.months.first.term.index, 3);
      expect(r.months.first.term.startUtc, r.startUtc);
      expect(r.months.last.endUtc, r.endUtc);
      for (var i = 1; i < 12; i++) {
        expect(r.months[i].term.startUtc, r.months[i - 1].endUtc);
        expect(r.months[i].pillar.index, (r.months[i - 1].pillar.index + 1) % 60);
      }
      const p = PersonalEngine();
      final info = BirthInfo.fromInstant(birth, settings: s);
      expect(r.overall.score, p.fortune(info, DateTime(year, 7, 1), PanUnit.year, settings: s).verdict!.score);
      final m = r.months[4];
      expect(m.verdict.score,
          p.fortune(info, m.term.startUtc.add(const Duration(days: 1)), PanUnit.month, settings: s).verdict!.score);
      expect(r.topics.keys, containsAll([NatalTopic.career, NatalTopic.wealth, NatalTopic.love]));
      expect(r.luckyDirs.every((v) => v.recommended), isTrue);
      expect(r.avoidDirs.every((v) => v.level == TravelLevel.blocked), isTrue);
      expect(r.best().every((x) => x.good), isTrue);
      expect(r.care().every((x) => x.care), isTrue);
      expect(r.best().length, lessThanOrEqualTo(3));
    }
    expect(e.build(birth, 2027, settingsAt: (_) => s)!.pillar.toString(), '丁未');
  });

  test('大運：同本命報告；未設定性別時沒有', () {
    final steps = const NatalReportEngine().build(birth, male: true, now: DateTime(2027), settings: s).daYun;
    final r = e.build(birth, 2027, male: true, settingsAt: (_) => s)!;
    expect(r.daYun!.startYear, steps.lastWhere((d) => d.startYear <= 2027).startYear);
    expect(e.build(birth, steps[2].startYear, male: true, settingsAt: (_) => s)!.daYunChange, isTrue);
    expect(e.build(birth, 2027, settingsAt: (_) => s)!.daYun, isNull);
  });
}

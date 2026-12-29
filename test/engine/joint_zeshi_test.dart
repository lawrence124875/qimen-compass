import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/engine/engine.dart';

/// 多人共同擇時。
void main() {
  const planner = ZeShiPlanner();
  final from = DateTime.utc(2026, 11, 17, 4);
  final a = ZeShiPerson(name: 'A', birth: BirthInfo.fromInstant(DateTime.utc(1984, 6, 1, 4)));
  final b = ZeShiPerson(name: 'B', birth: BirthInfo.fromInstant(DateTime.utc(1990, 5, 6, 4)));

  test('整體分數＝最不合的那位；沖生年的人最多「小阻」', () {
    final slots = planner.scan(from, ZeShiEvent.wedding, days: 30, people: [a, b]);
    expect(slots, isNotEmpty);
    var clashes = 0;
    for (final s in slots) {
      expect(s.people.map((p) => p.name), ['A', 'B']);
      final low = s.people.map((p) => p.score).reduce((x, y) => x < y ? x : y);
      expect(s.score, low);
      for (final (i, p) in s.people.indexed) {
        final who = [a, b][i];
        expect(p.clash, (s.chart.day.branch + 6) % 12 == who.birth.year.branch);
        if (p.clash) {
          clashes++;
          expect(p.score, lessThanOrEqualTo(ZeShiPlanner.clashCap));
          expect(s.suitsAll, isFalse);
        } else {
          // 同一門、同一宮的單人評分
          expect(p.score, ZeShiPlanner.scorePalace(s.chart, s.door, s.palace, ZeShiEvent.wedding, birth: who.birth).$1);
        }
      }
    }
    expect(clashes, greaterThan(0));
  });

  test('排序：分數高的在前，同分看全員總分', () {
    final r = planner.pick(planner.scan(from, ZeShiEvent.moveIn, days: 90, people: [a, b]), top: 20, perDay: 12);
    for (var i = 1; i < r.length; i++) {
      expect(r[i].score, lessThanOrEqualTo(r[i - 1].score));
      if (r[i].score == r[i - 1].score) expect(r[i].peopleTotal, lessThanOrEqualTo(r[i - 1].peopleTotal));
    }
  });

  test('沒有參與者時與原本的單人擇時相同', () {
    final x = planner.scan(from, ZeShiEvent.contract, days: 7, birth: a.birth);
    expect(x.every((s) => s.people.isEmpty && s.suitsAll), isTrue);
  });
}

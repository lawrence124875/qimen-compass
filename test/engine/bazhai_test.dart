import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/engine/engine.dart';

void main() {
  test('命卦驗算年份', () {
    expect(BaZhai.kuaOfYear(1980, male: true), 2);
    expect(BaZhai.kuaOfYear(1984, male: true), 7);
    expect(BaZhai.kuaOfYear(1986, male: true), 2); // 5 寄坤
    expect(BaZhai.kuaOfYear(2000, male: true), 9);
    expect(BaZhai.kuaOfYear(1980, male: false), 4);
    expect(BaZhai.kuaOfYear(1985, male: false), 9);
    expect(BaZhai.kuaOfYear(1986, male: false), 1);
    expect(BaZhai.kuaOfYear(2000, male: false), 6);
    // 女 5 寄艮：r=1（1981）→ 5 → 8
    expect(BaZhai.kuaOfYear(1981, male: false), 8);
    for (var y = 1900; y < 2100; y++) {
      for (final m in [true, false]) {
        final k = BaZhai.kuaOfYear(y, male: m);
        expect(kuaNames.containsKey(k), isTrue, reason: '$y $m → $k');
      }
    }
  });

  test('立春前後邊界（2025 立春：北京時間 02-03 22:10）', () {
    const s = TimeSettings(utcOffset: Duration(hours: 8));
    final before = DateTime.utc(2025, 2, 3, 13); // 21:00 北京
    final after = DateTime.utc(2025, 2, 3, 15); // 23:00 北京
    expect(BaZhai.pillarYear(before, settings: s), 2024);
    expect(BaZhai.pillarYear(after, settings: s), 2025);
    expect(BaZhai.kuaOf(before, male: true, settings: s), BaZhai.kuaOfYear(2024, male: true));
    expect(BaZhai.kuaOf(after, male: true, settings: s), BaZhai.kuaOfYear(2025, male: true));
    expect(BaZhai.pillarYear(DateTime.utc(1990, 1, 10, 4), settings: s), 1989);
    expect(BaZhai.pillarYear(DateTime.utc(1990, 6, 10, 4), settings: s), 1990);
  });

  test('東四命／西四命', () {
    expect([for (final k in kuaNames.keys) if (BaZhai.isEast(k)) k], [1, 3, 4, 9]);
  });

  test('八卦八方表', () {
    // 生氣、天醫、延年、伏位、禍害、六煞、五鬼、絕命（北1 西南2 東3 東南4 西北6 西7 東北8 南9）
    const expected = {
      1: [4, 3, 9, 1, 7, 6, 8, 2],
      2: [8, 7, 6, 2, 3, 9, 4, 1],
      3: [9, 1, 4, 3, 2, 8, 6, 7],
      4: [1, 9, 3, 4, 6, 7, 2, 8],
      6: [7, 8, 2, 6, 4, 1, 3, 9],
      7: [6, 2, 8, 7, 1, 4, 9, 3],
      8: [2, 6, 7, 8, 9, 3, 1, 4],
      9: [3, 4, 1, 9, 8, 2, 7, 6],
    };
    for (final e in expected.entries) {
      final m = BaZhai.starsOf(e.key);
      expect(m.length, 8, reason: '${e.key} 八方不重複');
      expect(m.containsKey(5), isFalse);
      for (final s in BaZhaiStar.values) {
        expect(BaZhai.palaceOf(e.key, s), e.value[s.index], reason: '${kuaNames[e.key]} ${s.zh}');
        expect(m[e.value[s.index]], s);
      }
      // 伏位＝本卦宮；吉方都在同組
      expect(BaZhai.palaceOf(e.key, BaZhaiStar.fuWei), e.key);
      for (final s in BaZhaiStar.values) {
        expect(BaZhai.isEast(BaZhai.palaceOf(e.key, s)) == BaZhai.isEast(e.key), s.good);
      }
    }
  });

  test('宅命相配', () {
    expect(BaZhai.houseKua(1), 1);
    expect(BaZhai.houseKua(5), isNull);
    expect(BaZhai.matches(1, 9), isTrue); // 坎命住離宅
    expect(BaZhai.matches(1, 6), isFalse);
    expect(BaZhai.matches(2, 8), isTrue);
    expect(BaZhai.matches(7, 3), isFalse);
  });
}

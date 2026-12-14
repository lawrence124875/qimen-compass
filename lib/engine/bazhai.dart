import 'calendar_service.dart';
import 'ganzhi.dart';
import 'qimen_types.dart';

/// 八宅命卦（HANDOFF §15）：只看出生年（立春為界）與性別，四吉四凶方位一輩子不變。
/// 與奇門宅盤（隨時間起盤）並存。方位用洛書宮位：北1、西南2、東3、東南4、西北6、西7、東北8、南9。

/// 八星：生氣、天醫、延年、伏位（吉）｜禍害、六煞、五鬼、絕命（凶）。[rank] 0＝上吉 … 7＝最凶。
enum BaZhaiStar {
  shengQi('生氣', '貪狼', Element.wood, true, 0),
  tianYi('天醫', '巨門', Element.earth, true, 1),
  yanNian('延年', '武曲', Element.metal, true, 2),
  fuWei('伏位', '左輔', Element.wood, true, 3),
  huoHai('禍害', '祿存', Element.earth, false, 4),
  liuSha('六煞', '文曲', Element.water, false, 5),
  wuGui('五鬼', '廉貞', Element.fire, false, 6),
  jueMing('絕命', '破軍', Element.metal, false, 7);

  const BaZhaiStar(this.zh, this.starZh, this.element, this.good, this.rank);

  final String zh;

  /// 九星名（貪狼、巨門…）。
  final String starZh;
  final Element element;
  final bool good;
  final int rank;

  /// 等級：0 上吉、1 吉、2 小吉、3 小凶、4 次凶、5 大凶。
  int get grade => switch (this) {
        shengQi => 0,
        tianYi || yanNian => 1,
        fuWei => 2,
        huoHai => 3,
        liuSha => 4,
        wuGui || jueMing => 5,
      };

  Luck get luck => good ? Luck.good : (this == huoHai ? Luck.neutral : Luck.bad);

  /// 大凶（五鬼、絕命）。
  bool get severe => this == wuGui || this == jueMing;
}

/// 八卦名（命卦／宅卦，1–9，無 5）。
const kuaNames = {1: '坎', 2: '坤', 3: '震', 4: '巽', 6: '乾', 7: '兌', 8: '艮', 9: '離'};

/// 八方表：命卦 → 八星依序（生氣、天醫、延年、伏位、禍害、六煞、五鬼、絕命）所在宮位。
const _table = <int, List<int>>{
  1: [4, 3, 9, 1, 7, 6, 8, 2],
  2: [8, 7, 6, 2, 3, 9, 4, 1],
  3: [9, 1, 4, 3, 2, 8, 6, 7],
  4: [1, 9, 3, 4, 6, 7, 2, 8],
  6: [7, 8, 2, 6, 4, 1, 3, 9],
  7: [6, 2, 8, 7, 1, 4, 9, 3],
  8: [2, 6, 7, 8, 9, 3, 1, 4],
  9: [3, 4, 1, 9, 8, 2, 7, 6],
};

class BaZhai {
  const BaZhai._();

  /// 由八字年柱的年份（已依立春）與性別算命卦。5 男寄坤 2、女寄艮 8。
  static int kuaOfYear(int year, {required bool male}) {
    final r = year % 9;
    var k = male ? (2 - r) % 9 : (r + 4) % 9; // Dart 的 % 對正除數恆非負
    if (k == 0) k = 9;
    if (k == 5) k = male ? 2 : 8;
    return k;
  }

  /// 立春為界的年份：年柱干支對到西元年（立春前出生算前一年）。
  static int pillarYear(DateTime birth, {TimeSettings settings = const TimeSettings()}) {
    final gz = const CalendarService().momentAt(birth, settings).year.index;
    final clockYear = const CalendarService().clockTime(birth.toUtc(), settings).year;
    // 1984＝甲子（0）
    for (final y in [clockYear, clockYear - 1, clockYear + 1]) {
      if ((y - 1984) % 60 == gz) return y;
    }
    return clockYear;
  }

  static int kuaOf(DateTime birth, {required bool male, TimeSettings settings = const TimeSettings()}) =>
      kuaOfYear(pillarYear(birth, settings: settings), male: male);

  /// 東四命／東四宅：坎、震、巽、離。
  static bool isEast(int kua) => const {1, 3, 4, 9}.contains(kua);

  /// 命卦的八星落宮：宮位 → 星。
  static Map<int, BaZhaiStar> starsOf(int kua) {
    final row = _table[kua]!;
    return {for (final s in BaZhaiStar.values) row[s.index]: s};
  }

  /// 某星在哪一宮。
  static int palaceOf(int kua, BaZhaiStar star) => _table[kua]![star.index];

  /// 宅卦＝坐方的卦（坐北＝坎宅…），即坐方宮位；坐方為中宮時無宅卦。
  static int? houseKua(int sittingPalace) => kuaNames.containsKey(sittingPalace) ? sittingPalace : null;

  /// 宅命相配：同屬東四或同屬西四。
  static bool matches(int kua, int houseKua) => isEast(kua) == isEast(houseKua);
}

import 'dart:math' as math;

import 'package:lunar/lunar.dart';

import 'ganzhi.dart';

/// 二十四節氣，序號自冬至起（0＝冬至 … 23＝大雪）。
const List<String> solarTermNames = [
  '冬至', '小寒', '大寒', '立春', '雨水', '驚蟄', '春分', '清明', '穀雨', '立夏', '小滿', '芒種', //
  '夏至', '小暑', '大暑', '立秋', '處暑', '白露', '秋分', '寒露', '霜降', '立冬', '小雪', '大雪',
];

/// `lunar` 套件的節氣名稱（簡體），順序同 [solarTermNames]。
const List<String> _lunarTermNames = [
  '冬至', '小寒', '大寒', '立春', '雨水', '惊蛰', '春分', '清明', '谷雨', '立夏', '小满', '芒种', //
  '夏至', '小暑', '大暑', '立秋', '处暑', '白露', '秋分', '寒露', '霜降', '立冬', '小雪', '大雪',
];

/// 子時換日方式。
enum ZiHourMode {
  /// 23 點起即算次日（日柱、時柱都用次日），奇門常用，預設。
  nextDay,

  /// 分早晚子時：23–24 點為晚子時，日柱仍用當日，時柱用次日子時的干支。
  lateZi,
}

/// 時間設定：時區、真太陽時、子時換日。
class TimeSettings {
  const TimeSettings({
    this.utcOffset = const Duration(hours: 8),
    this.trueSolarTime = false,
    this.longitude,
    this.ziHour = ZiHourMode.nextDay,
    this.offsetAt,
    this.wallOffsetAt,
  }) : assert(!trueSolarTime || longitude != null, '真太陽時需要經度');

  /// 使用者所在時區的排盤時差（標準時，不含夏令時）；有 [offsetAt] 時以它為準。
  final Duration utcOffset;

  /// 逐時刻的排盤時差：掃描好幾天時跨過換時間日也正確。null＝一律用 [utcOffset]。
  final Duration Function(DateTime utc)? offsetAt;

  /// 逐時刻的當地鐘面時差（含夏令時間）：只用來判斷「今天」「7–21 點」這類給人看的時段，不影響排盤。
  final Duration Function(DateTime utc)? wallOffsetAt;

  /// [utc] 當下的排盤時差。
  Duration offsetOf(DateTime utc) => offsetAt?.call(utc) ?? utcOffset;

  /// [utc] 當下的當地鐘面時差。
  Duration wallOffsetOf(DateTime utc) => wallOffsetAt?.call(utc) ?? offsetOf(utc);

  /// 當地日期 [y]-[m]-[d] 零時（鐘面）的 UTC 時刻。
  DateTime dayStartUtc(int y, int m, int d) {
    final naive = DateTime.utc(y, m, d);
    final guess = naive.subtract(wallOffsetOf(naive.subtract(utcOffset)));
    return naive.subtract(wallOffsetOf(guess));
  }

  /// 是否依經度修正為真太陽時（平太陽時＋均時差）。
  final bool trueSolarTime;

  /// 東經為正，西經為負。
  final double? longitude;

  final ZiHourMode ziHour;
}

/// 一個節氣的交節時刻。
class SolarTerm {
  const SolarTerm(this.index, this.startUtc);

  /// 0＝冬至 … 23＝大雪。
  final int index;
  final DateTime startUtc;

  String get name => solarTermNames[index];

  /// 陽遁（冬至～芒種）。
  bool get isYang => index < 12;

  @override
  String toString() => '$name@${startUtc.toIso8601String()}';
}

/// 某一時刻的曆法資料（四柱、節氣）。
class CalendarMoment {
  const CalendarMoment({
    required this.instantUtc,
    required this.clock,
    required this.dayNumber,
    required this.year,
    required this.month,
    required this.day,
    required this.hour,
    required this.term,
  });

  /// 真實時刻（UTC）。
  final DateTime instantUtc;

  /// 排盤用的鐘面時間（當地標準時或真太陽時；以 UTC 欄位表示，不受裝置時區影響）。
  final DateTime clock;

  /// 日柱對應的儒略日數（已處理子時換日）。
  final int dayNumber;

  final GanZhi year;
  final GanZhi month;
  final GanZhi day;
  final GanZhi hour;

  /// 目前所在節氣（依真實時刻判斷）。
  final SolarTerm term;
}

/// 曆法服務：包裝 `lunar`（6tail）取得節氣，干支由儒略日自行推算。
/// 純 Dart，日後可抽成共用套件。
class CalendarService {
  const CalendarService();

  static const _beijing = Duration(hours: 8);

  /// 取得某一時刻的曆法資料。
  CalendarMoment momentAt(DateTime instant, TimeSettings settings) {
    final utc = instant.toUtc();
    final clock = clockTime(utc, settings);
    final civil = civilDayNumber(clock);
    final late = clock.hour == 23;
    final dayNumber = late && settings.ziHour == ZiHourMode.nextDay ? civil + 1 : civil;
    final day = dayGanZhi(dayNumber);
    final hourBranch = ((clock.hour + 1) ~/ 2) % 12;
    // 五鼠遁：子時天干＝(日干 % 5) × 2；晚子時用次日日干。
    final hourDayStem = late ? dayGanZhi(civil + 1).stem : day.stem;
    final hour = GanZhi.of(((hourDayStem % 5) * 2 + hourBranch) % 10, hourBranch);

    final term = termAt(utc);
    final (year, month) = _yearMonth(utc, term);
    return CalendarMoment(
      instantUtc: utc,
      clock: clock,
      dayNumber: dayNumber,
      year: year,
      month: month,
      day: day,
      hour: hour,
      term: term,
    );
  }

  /// 節氣起點 → 年柱、月柱。兩者只在交節時改變，同一節氣內不必重算 lunar（一次約 1 ms，
  /// 小工具 7 天資料要算數百次，舊手機會卡住畫面數秒）。
  static final _pillars = <int, (GanZhi, GanZhi)>{};

  /// 年柱、月柱依節氣交接的真實時刻（lunar 以北京時間計）。
  static (GanZhi, GanZhi) _yearMonth(DateTime utc, SolarTerm term) {
    if (_pillars.length > 2000) _pillars.clear();
    return _pillars[term.startUtc.millisecondsSinceEpoch] ??= () {
      final bj = utc.add(_beijing);
      final lunar = Solar.fromYmdHms(bj.year, bj.month, bj.day, bj.hour, bj.minute, bj.second).getLunar();
      return (GanZhi.parse(lunar.getYearInGanZhiExact()), GanZhi.parse(lunar.getMonthInGanZhiExact()));
    }();
  }

  /// 鐘面時間：時區標準時，或真太陽時（經度 × 4 分鐘＋均時差）。
  DateTime clockTime(DateTime utc, TimeSettings s) {
    utc = utc.toUtc();
    if (!s.trueSolarTime) return utc.add(s.offsetOf(utc));
    final mean = utc.add(Duration(microseconds: (s.longitude! * 4 * 60 * 1e6).round()));
    return mean.add(Duration(microseconds: (equationOfTime(utc) * 60 * 1e6).round()));
  }

  /// 給人看的當地鐘面時間（含夏令時間）：過濾「7–21 點」、分日用。沒給 [TimeSettings.wallOffsetAt] 時同 [clockTime]。
  DateTime wallTime(DateTime utc, TimeSettings s) =>
      s.wallOffsetAt == null ? clockTime(utc, s) : utc.toUtc().add(s.wallOffsetOf(utc.toUtc()));

  /// 均時差（分鐘，真太陽時－平太陽時），NOAA 近似式，誤差約 ±0.5 分。
  static double equationOfTime(DateTime utc) {
    final start = DateTime.utc(utc.year);
    final doy = utc.difference(start).inMinutes / 1440.0; // 0 起算
    final daysInYear = DateTime.utc(utc.year + 1).difference(start).inDays;
    final g = 2 * math.pi / daysInYear * (doy - 0.5);
    return 229.18 *
        (0.000075 +
            0.001868 * math.cos(g) -
            0.032077 * math.sin(g) -
            0.014615 * math.cos(2 * g) -
            0.040849 * math.sin(2 * g));
  }

  /// 鐘面日期的儒略日數（整數，該日中午）。
  static int civilDayNumber(DateTime clock) {
    final a = (14 - clock.month) ~/ 12;
    final y = clock.year + 4800 - a;
    final m = clock.month + 12 * a - 3;
    return clock.day + (153 * m + 2) ~/ 5 + 365 * y + y ~/ 4 - y ~/ 100 + y ~/ 400 - 32045;
  }

  /// 儒略日數 → 日柱。（2000-01-01 為戊午日，JDN 2451545）
  static GanZhi dayGanZhi(int dayNumber) => GanZhi((dayNumber + 49) % 60);

  /// 某一時刻所在的節氣。
  SolarTerm termAt(DateTime instantUtc) {
    final utc = instantUtc.toUtc();
    final terms = termsBetween(utc.subtract(const Duration(days: 40)), utc.add(const Duration(days: 1)));
    return terms.lastWhere((t) => !t.startUtc.isAfter(utc));
  }

  /// [fromUtc]～[toUtc] 之間（含）所有節氣交節時刻，依時間排序。
  List<SolarTerm> termsBetween(DateTime fromUtc, DateTime toUtc) {
    final seen = <int, SolarTerm>{};
    for (var y = fromUtc.year - 1; y <= toUtc.year + 1; y++) {
      for (final t in _termsOfTable(y)) {
        if (t.startUtc.isBefore(fromUtc) || t.startUtc.isAfter(toUtc)) continue;
        // 同一節氣在相鄰年份表中會重複出現，以分鐘為鍵去重。
        seen[t.startUtc.millisecondsSinceEpoch ~/ 60000] = t;
      }
    }
    return seen.values.toList()..sort((a, b) => a.startUtc.compareTo(b.startUtc));
  }

  static final _tables = <int, List<SolarTerm>>{};

  /// lunar 某一年的節氣表（天文計算較慢，每年只算一次）。
  static List<SolarTerm> _termsOfTable(int y) {
    if (_tables.length > 300) _tables.clear();
    return _tables[y] ??= [
      for (final e in Lunar.fromYmd(y, 6, 1).getJieQiTable().entries)
        if (_termIndex(e.key) case final idx when idx >= 0)
          SolarTerm(
              idx,
              DateTime.utc(e.value.getYear(), e.value.getMonth(), e.value.getDay(), e.value.getHour(),
                      e.value.getMinute(), e.value.getSecond())
                  .subtract(_beijing)),
    ];
  }

  static int _termIndex(String key) {
    const pinyin = {
      'DONG_ZHI': 0, 'XIAO_HAN': 1, 'DA_HAN': 2, 'LI_CHUN': 3, 'YU_SHUI': 4, 'JING_ZHE': 5, 'DA_XUE': 23, //
    };
    return pinyin[key] ?? _lunarTermNames.indexOf(key);
  }
}

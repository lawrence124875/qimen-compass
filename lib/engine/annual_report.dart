import 'calendar_service.dart';
import 'chuxing.dart';
import 'direction.dart';
import 'ganzhi.dart';
import 'natal_report.dart';
import 'personal.dart';
import 'qimen_types.dart';
import 'shijia_engine.dart';

/// 年度運勢報告：以立春換年。年盤看全年（年命宮總評、事業／財運／感情、全年吉方），
/// 十二個「節」的月盤看每月（年命宮吉凶、當月最有利的方面、當月吉方）。
/// 計分與本命報告、流年流月同一套（[DirectionPlanner.judge]、[PersonalEngine.fortune]），兩邊等級一定相同。

/// 一個月（節 → 下一個節）。
class AnnualMonth {
  const AnnualMonth({
    required this.term,
    required this.endUtc,
    required this.pillar,
    required this.verdict,
    this.focus,
    this.luckyDir,
  });

  /// 該月起始的節。
  final SolarTerm term;
  final DateTime endUtc;
  final GanZhi pillar;

  /// 年命宮吉凶。
  final DirectionVerdict verdict;

  /// 事業、財運、感情中當月分數最高且達「吉」者；都不到時 null。
  final NatalTopic? focus;

  /// 當月本命吉方（宮）；沒有達「吉」的方位時 null。
  final int? luckyDir;

  bool get good => verdict.recommended;
  bool get care => verdict.level == TravelLevel.minor || verdict.level == TravelLevel.blocked;
}

class AnnualReport {
  const AnnualReport({
    required this.year,
    required this.pillar,
    required this.startUtc,
    required this.endUtc,
    required this.chart,
    required this.overall,
    required this.topics,
    required this.luckyDirs,
    required this.avoidDirs,
    required this.months,
    this.daYun,
    this.daYunChange = false,
  });

  /// 立春所在的西元年。
  final int year;
  final GanZhi pillar;

  /// 今年立春、明年立春。
  final DateTime startUtc, endUtc;
  final QimenChart chart;

  /// 年命宮吉凶（同流年）。
  final DirectionVerdict overall;

  /// 事業、財運、感情在年盤上的落宮。
  final Map<NatalTopic, TopicReading> topics;

  /// 本命吉方中年盤也達「吉」者（最多 2 個）；年盤上受阻的方位（最多 2 個，分數低的在前）。
  final List<DirectionVerdict> luckyDirs, avoidDirs;
  final List<AnnualMonth> months;

  /// 這一年所在的大運；未設定性別或還沒起運時 null。
  final DaYunStep? daYun;
  final bool daYunChange;

  /// 最順的月份（達「吉」以上，分數高的前 [n] 個，依時間排序）。
  List<AnnualMonth> best([int n = 3]) => _top(months.where((m) => m.good), n, -1);

  /// 要留意的月份（小阻、阻，分數低的前 [n] 個，依時間排序）。
  List<AnnualMonth> care([int n = 3]) => _top(months.where((m) => m.care), n, 1);

  static List<AnnualMonth> _top(Iterable<AnnualMonth> src, int n, int sign) {
    final list = src.toList()
      ..sort((a, b) {
        final c = sign * a.verdict.score.compareTo(b.verdict.score);
        return c != 0 ? c : a.term.startUtc.compareTo(b.term.startUtc);
      });
    return list.take(n).toList()..sort((a, b) => a.term.startUtc.compareTo(b.term.startUtc));
  }
}

class AnnualReportEngine {
  const AnnualReportEngine({this.engine = const ShiJiaEngine()});

  final ShiJiaEngine engine;

  static const _liChun = 3;

  /// 西元 [year] 年的立春時刻。
  DateTime liChun(int year) => engine.calendar
      .termsBetween(DateTime.utc(year, 1, 20), DateTime.utc(year, 2, 20))
      .firstWhere((t) => t.index == _liChun)
      .startUtc;

  /// [now] 所在的年（立春前算前一年）。
  int yearOf(DateTime now) {
    final utc = now.toUtc();
    return utc.isBefore(liChun(utc.year)) ? utc.year - 1 : utc.year;
  }

  /// 預設看哪一年：離下一個立春 [lead] 以內就看新的一年。
  int defaultYear(DateTime now, {Duration lead = const Duration(days: 60)}) => yearOf(now.add(lead));

  /// 此刻頁顯示入口卡的時段：立春前 45 天到立春後 25 天；其餘時間回傳 null。
  int? seasonYear(DateTime now) {
    final y = yearOf(now.add(const Duration(days: 45)));
    final d = now.toUtc().difference(liChun(y));
    return d <= const Duration(days: 25) ? y : null;
  }

  /// 年命宮找不到時回傳 null（正常盤面不會發生）。
  AnnualReport? build(
    DateTime birth,
    int year, {
    bool? male,
    TimeSettings Function(DateTime at)? settingsAt,
    JuMethod method = JuMethod.chaiBu,
  }) {
    TimeSettings st(DateTime t) => settingsAt?.call(t) ?? const TimeSettings();
    final personal = PersonalEngine(engine: engine);
    final natal = personal.natal(birth, settings: st(birth), method: method);
    final info = natal.birth;

    // 7 月 1 日與本命報告、流年分頁同一個取樣點
    final mid = DateTime(year, 7, 1);
    final fy = personal.fortune(info, mid, PanUnit.year, settings: st(mid), method: method);
    final overall = fy.verdict;
    if (overall == null) return null;
    final chart = fy.chart;

    final start = liChun(year), end = liChun(year + 1);
    final jie = engine.calendar
        .termsBetween(start.subtract(const Duration(hours: 1)), end.add(const Duration(hours: 1)))
        .where((t) => t.index.isOdd)
        .toList();
    final months = <AnnualMonth>[];
    for (var i = 0; i + 1 < jie.length; i++) {
      final at = jie[i].startUtc.add(const Duration(days: 1));
      final f = personal.fortune(info, at, PanUnit.month, settings: st(at), method: method);
      final v = f.verdict;
      if (v == null) continue;
      final scores = [
        for (final e in _topics(f.chart, male).entries) (e.key, DirectionPlanner.judge(f.chart, e.value)),
      ]..removeWhere((x) => !x.$2.recommended);
      // 同分時依事業、財運、感情的順序
      NatalTopic? focus;
      var top = -99;
      for (final (t, x) in scores) {
        if (x.score > top) {
          top = x.score;
          focus = t;
        }
      }
      months.add(AnnualMonth(
        term: jie[i],
        endUtc: jie[i + 1].startUtc,
        pillar: f.chart.month,
        verdict: v,
        focus: focus,
        luckyDir: natalLuckyIn(natal, f.chart, limit: 1).where((x) => x.recommended).firstOrNull?.palace,
      ));
    }

    final self = stemPalace(chart, info.dayStem);
    final lucky = natalLuckyIn(natal, chart).where((v) => v.recommended).toList();
    final avoid = [for (final p in palaceRing) DirectionPlanner.judge(chart, p)]
      ..removeWhere((v) => v.level != TravelLevel.blocked)
      ..sort((a, b) => a.score.compareTo(b.score));

    // 大運沿用本命報告的算法
    final steps = NatalReportEngine(engine: engine)
        .build(birth, male: male, now: mid, settings: st(birth), method: method, steps: 12, keyYearSpan: 0)
        .daYun;

    return AnnualReport(
      year: year,
      pillar: chart.year,
      startUtc: start,
      endUtc: end,
      chart: chart,
      overall: overall,
      topics: {
        for (final e in _topics(chart, male).entries)
          e.key: TopicReading(
            verdict: DirectionPlanner.judge(chart, e.value),
            relation: self == null || self == e.value ? null : relationTo(e.value, self),
          ),
      },
      luckyDirs: lucky,
      avoidDirs: avoid.take(2).toList(),
      months: months,
      daYun: steps.where((d) => d.startYear <= year).lastOrNull,
      daYunChange: steps.any((d) => d.startYear == year),
    );
  }

  /// 事業看開門、財運看生門、感情男看乙女看庚（未設定性別看六合），同本命報告。
  static Map<NatalTopic, int> _topics(QimenChart chart, bool? male) {
    final love = male == null
        ? chart.palaces.values.where((c) => c.god == God.liuHe).firstOrNull?.palace
        : stemPalace(chart, male ? 1 : 6);
    return {
      NatalTopic.career: chart.palaceOfDoor(Door.kai),
      NatalTopic.wealth: chart.palaceOfDoor(Door.sheng),
      if (love != null) NatalTopic.love: love,
    };
  }
}

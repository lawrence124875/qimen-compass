import 'calendar_service.dart';
import 'chuxing.dart';
import 'geju.dart';
import 'ganzhi.dart';
import 'qimen_types.dart';
import 'shijia_engine.dart';

/// 擇時擇日的情境與用神（HANDOFF §7；V2 起規則表移到 qimen-content）。
enum ZeShiEvent {
  /// 簽約：開門，六合加分（契約、合作）。
  contract([Door.kai], God.liuHe),

  /// 開幕、開業：生門、開門取佳，值符加分。
  opening([Door.sheng, Door.kai], God.zhiFu),

  /// 面試：開門，九天加分（求名、表現）。
  interview([Door.kai], God.jiuTian),

  /// 相親：休門，六合加分。
  dating([Door.xiu], God.liuHe),

  /// 訂婚：休門、生門取佳，六合加分。
  engagement([Door.xiu, Door.sheng], God.liuHe),

  /// 遠行：開、休、生三吉門取佳，九天加分。
  journey([Door.kai, Door.xiu, Door.sheng], God.jiuTian),

  /// 結婚：休門、生門取佳，六合加分（婚姻和合）。
  wedding([Door.xiu, Door.sheng], God.liuHe),

  /// 入宅搬家：生門，九地加分（安居穩固）。
  moveIn([Door.sheng], God.jiuDi),

  /// 動土裝修：生門，九地加分（土地之神）。
  groundbreaking([Door.sheng], God.jiuDi),

  /// 買房買車：生門、開門取佳，太陰加分（暗中得利、議價）。
  purchase([Door.sheng, Door.kai], God.taiYin),

  /// 求財投資：生門，值符加分。
  wealth([Door.sheng], God.zhiFu),

  /// 考試：景門，九天加分（文書、揚名）。
  exam([Door.jingScene], God.jiuTian),

  /// 就醫手術：生門、開門取佳，天心星加分（醫藥之星；乙奇另由三奇加分）。
  medical([Door.sheng, Door.kai], God.taiYin, Star.xin),

  /// 談判訴訟：開門、景門取佳，值符加分（貴人、主事者）。
  negotiation([Door.kai, Door.jingScene], God.zhiFu),

  /// 靜坐冥想：休門（休養）、杜門（隱修）取佳，太陰加分（清靜）。
  meditation([Door.xiu, Door.du], God.taiYin),

  /// 營業時段：生門、開門取佳，值符加分（一週時段表）。
  business([Door.sheng, Door.kai], God.zhiFu),

  /// 發訊息（投履歷、寄信、傳訊、告白、催款、提案）：景門（文書訊息）、開門取佳，六合加分（溝通）。
  message([Door.jingScene, Door.kai], God.liuHe),

  /// 道歉和解：休門（和緩、人際），六合加分（化解誤會）。
  reconcile([Door.xiu], God.liuHe),

  /// 拜見長輩主管：休門（求見尊長），值符加分（貴人、主事者）。
  visitElder([Door.xiu], God.zhiFu),

  /// 比賽競爭：傷門（競爭、爭勝），九天加分（氣勢、出頭）。
  compete([Door.shang], God.jiuTian),

  /// 討債催款：傷門（追討），值符加分（有人撐腰、對方肯付）。
  debt([Door.shang], God.zhiFu),

  /// 宣傳發布（上架、發表、廣告、直播）：景門（光明、名聲），九天加分（傳得遠）。
  publicity([Door.jingScene], God.jiuTian),

  /// 自訂：門與神由使用者選（[ZeShiSpec]），這裡只是預設值。
  custom([Door.kai], God.zhiFu);

  const ZeShiEvent(this.doors, this.favoredGod, [this.favoredStar]);
  final List<Door> doors;

  /// 此情境特別加分的八神。
  final God favoredGod;

  /// 此情境特別加分的九星（選填）。
  final Star? favoredStar;

  ZeShiSpec get spec => ZeShiSpec(doors: doors, favoredGod: favoredGod, favoredStar: favoredStar);
}

/// 一個情境實際用的用神門與喜神（自訂情境由使用者選）。
class ZeShiSpec {
  const ZeShiSpec({required this.doors, required this.favoredGod, this.favoredStar});

  final List<Door> doors;
  final God favoredGod;
  final Star? favoredStar;
}

/// 計分項目（UI 用來列出理由）。
enum ZeShiFlag {
  // 加分
  wangXiang, // 用神門落宮旺相（宮生門或比和）
  goodGod, // 吉神同宮
  favoredGod, // 情境特別加分的神
  favoredStar, // 情境特別加分的星（例：就醫取天心）
  sanQi, // 三奇（乙丙丁）臨用神宮
  qingLong, // 青龍返首（天盤戊加地盤丙）
  feiNiao, // 飛鳥跌穴（天盤丙加地盤戊）
  goodStar, // 天輔、天禽、天心同宮
  sanDun, // 天遁、地遁、人遁
  natalFit, // 用神宮是本命吉方（[BirthInfo.natalPalaces]）
  mingJi, // 年命宮逢吉門
  // 扣分
  qiuSi, // 用神門受宮剋（囚死）
  menPo,
  kongWang,
  fuYin,
  fanYin,
  jiXing,
  ruMu,
  badGod,
  mingXiong, // 年命宮逢空亡或入墓
  badStar, // 天蓬、天芮同宮
  siXiong, // 四凶格（青龍逃走、白虎猖狂、朱雀投江、螣蛇夭矯）
  gengBing, // 太白入熒、熒入太白
}

/// 使用者生辰（選填）：年命（出生年干支）與日干。
class BirthInfo {
  const BirthInfo({required this.year, required this.day, this.natalPalaces = const {}});

  /// 由出生時刻推出年柱（依立春）與日柱。
  factory BirthInfo.fromInstant(DateTime birth, {TimeSettings settings = const TimeSettings()}) {
    final m = const CalendarService().momentAt(birth, settings);
    return BirthInfo(year: m.year, day: m.day);
  }

  final GanZhi year;
  final GanZhi day;

  /// 本命吉方的宮（`natalFavoredPalaces`）；擇時用神宮落在這裡加分。空＝不計。
  final Set<int> natalPalaces;

  BirthInfo withNatal(Iterable<int> palaces) => BirthInfo(year: year, day: day, natalPalaces: palaces.toSet());

  /// 年命在盤上取的天干：年干，甲年取所在旬遁藏的六儀。
  int get yearStem => year.stem == 0 ? xunHiddenStem[year.xunBranch]! : year.stem;

  /// 日干，甲日同理。
  int get dayStem => day.stem == 0 ? xunHiddenStem[day.xunBranch]! : day.stem;
}

/// 多人共同擇時的一位參與者。
class ZeShiPerson {
  const ZeShiPerson({required this.name, required this.birth});

  final String name;
  final BirthInfo birth;
}

/// 某個時段對一位參與者的評估。
class PersonFit {
  const PersonFit({required this.name, required this.score, required this.flags, required this.clash});

  final String name;

  /// 加上此人生辰後的分數；當天沖生年時最多算到「小阻」（[ZeShiPlanner.clashCap]）。
  final int score;

  /// 只列與此人生辰有關的加減分（年命、本命吉方）；盤本身的理由在 [ZeShiSlot.flags]。
  final List<ZeShiFlag> flags;

  /// 當天日支沖此人生年。
  final bool clash;

  TravelLevel get level => ZeShiSlot.levelOf(score);
  bool get suits => score >= 5;
}

/// 一個候選時段的分數。
class ZeShiSlot {
  const ZeShiSlot({
    required this.startUtc,
    required this.endUtc,
    required this.chart,
    required this.door,
    required this.palace,
    required this.score,
    required this.flags,
    this.people = const [],
  });

  final DateTime startUtc, endUtc;
  final QimenChart chart;
  final Door door;
  final int palace;
  final int score;
  final List<ZeShiFlag> flags;

  /// 多人共同擇時：每位參與者的評估；[score] 取其中最低的一位。單人時為空。
  final List<PersonFit> people;

  /// 每位參與者都達「吉」以上且當天不沖生年。
  bool get suitsAll => people.every((p) => p.suits);

  /// 同分時的次要排序：全員總分。
  int get peopleTotal => people.fold(0, (a, p) => a + p.score);

  double get bearing => palaceBearing[palace]!;

  /// 五級（比照出行訣門檻，分數範圍較寬）。
  TravelLevel get level => levelOf(score);

  static TravelLevel levelOf(int score) => score >= 7
      ? TravelLevel.great
      : score >= 5
          ? TravelLevel.good
          : score >= 3
              ? TravelLevel.neutral
              : score >= 1
                  ? TravelLevel.minor
                  : TravelLevel.blocked;
}

/// 擇時擇日：掃描未來 N 天的時盤，依情境打分，列出前幾名。
class ZeShiPlanner {
  const ZeShiPlanner({this.chuXing = const ChuXingPlanner()});

  final ChuXingPlanner chuXing;
  ShiJiaEngine get engine => chuXing.engine;

  /// 從 [from] 起 [days] 天，只看鐘面時間 [fromHour]–[toHour] 開始的時辰（[toHour] 可到 24＝全天）；
  /// 依分數排序取前 [top] 名，同一天最多 [perDay] 個。
  List<ZeShiSlot> best(
    DateTime from,
    ZeShiEvent event, {
    int days = 7,
    int top = 5,
    int perDay = 2,
    int fromHour = 7,
    int toHour = 21,
    BirthInfo? birth,
    ZeShiSpec? spec,
    TimeSettings settings = const TimeSettings(),
    JuMethod method = JuMethod.chaiBu,
  }) {
    final all = scan(from, event,
        days: days, fromHour: fromHour, toHour: toHour, birth: birth, spec: spec, settings: settings, method: method);
    return pick(all, top: top, perDay: perDay, settings: settings);
  }

  /// 從候選時段依分數取前 [top] 名，同一天最多 [perDay] 個（分段掃描時用）。
  List<ZeShiSlot> pick(List<ZeShiSlot> candidates, {int top = 5, int perDay = 2, TimeSettings settings = const TimeSettings()}) {
    final all = [...candidates];
    all.sort((a, b) {
      var c = b.score.compareTo(a.score);
      if (c == 0) c = b.peopleTotal.compareTo(a.peopleTotal);
      return c != 0 ? c : a.startUtc.compareTo(b.startUtc);
    });
    final perDayCount = <int, int>{};
    final out = <ZeShiSlot>[];
    for (final s in all) {
      final key = _dayKey(s.startUtc, settings);
      if ((perDayCount[key] ?? 0) >= perDay) continue;
      perDayCount[key] = (perDayCount[key] ?? 0) + 1;
      out.add(s);
      if (out.length >= top) break;
    }
    return out;
  }

  /// 所有候選時段（依時間排序）。
  List<ZeShiSlot> scan(
    DateTime from,
    ZeShiEvent event, {
    int days = 7,
    int fromHour = 7,
    int toHour = 21,
    BirthInfo? birth,
    List<ZeShiPerson> people = const [],
    ZeShiSpec? spec,
    TimeSettings settings = const TimeSettings(),
    JuMethod method = JuMethod.chaiBu,
  }) {
    final out = <ZeShiSlot>[];
    var start = chuXing.slotStart(from, settings);
    final end = from.toUtc().add(Duration(days: days));
    while (start.isBefore(end)) {
      final next = chuXing.slotEnd(start, settings);
      final clock = engine.calendar.wallTime(start, settings);
      if (start.isAfter(from) && clock.hour >= fromHour && clock.hour < toHour) {
        out.add(evaluate(start, next, event, birth: birth, people: people, spec: spec, settings: settings, method: method));
      }
      start = next;
    }
    return out;
  }

  /// 從目前時辰起連續 [count] 個時辰（含目前這個），不排序；「發訊息時機」等看接下來幾小時用。
  List<ZeShiSlot> upcoming(
    DateTime from,
    ZeShiEvent event, {
    int count = 4,
    BirthInfo? birth,
    TimeSettings settings = const TimeSettings(),
    JuMethod method = JuMethod.chaiBu,
  }) {
    final out = <ZeShiSlot>[];
    var start = chuXing.slotStart(from, settings);
    for (var i = 0; i < count; i++) {
      final next = chuXing.slotEnd(start, settings);
      out.add(evaluate(start, next, event, birth: birth, settings: settings, method: method));
      start = next;
    }
    return out;
  }

  /// 當天沖生年的人最多算到「小阻」。
  static const clashCap = 2;

  /// 評估一個時辰（以中點起局），各用神門取最高分。
  /// 有 [people] 時（多人共同擇時）忽略 [birth]：同一個用神門對每人各評一次，以最不合的那位為準。
  ZeShiSlot evaluate(
    DateTime startUtc,
    DateTime endUtc,
    ZeShiEvent event, {
    BirthInfo? birth,
    List<ZeShiPerson> people = const [],
    ZeShiSpec? spec,
    TimeSettings settings = const TimeSettings(),
    JuMethod method = JuMethod.chaiBu,
  }) {
    final sp = spec ?? event.spec;
    final mid = startUtc.add(endUtc.difference(startUtc) ~/ 2);
    final chart = engine.compute(mid, settings: settings, method: method);
    ZeShiSlot? best;
    for (final d in sp.doors) {
      final p = chart.palaceOfDoor(d);
      final r = scorePalace(chart, d, p, event, birth: people.isEmpty ? birth : null, spec: sp);
      final fits = [for (final x in people) _fit(chart, d, p, event, x, sp)];
      final slot = ZeShiSlot(
        startUtc: startUtc,
        endUtc: endUtc,
        chart: chart,
        door: d,
        palace: p,
        score: fits.isEmpty ? r.$1 : fits.map((f) => f.score).reduce((a, b) => a < b ? a : b),
        flags: r.$2,
        people: fits,
      );
      if (best == null || slot.score > best.score || (slot.score == best.score && slot.peopleTotal > best.peopleTotal)) best = slot;
    }
    return best!;
  }

  static const _personalFlags = {ZeShiFlag.natalFit, ZeShiFlag.mingJi, ZeShiFlag.mingXiong};

  static PersonFit _fit(QimenChart chart, Door door, int palace, ZeShiEvent event, ZeShiPerson who, ZeShiSpec spec) {
    final r = scorePalace(chart, door, palace, event, birth: who.birth, spec: spec);
    final clash = (chart.day.branch + 6) % 12 == who.birth.year.branch;
    return PersonFit(
      name: who.name,
      score: clash && r.$1 > clashCap ? clashCap : r.$1,
      flags: r.$2.where(_personalFlags.contains).toList(),
      clash: clash,
    );
  }

  /// 計分：基礎 4 分，加分、扣分各 1。
  static (int, List<ZeShiFlag>) scorePalace(QimenChart chart, Door door, int palace, ZeShiEvent event,
      {BirthInfo? birth, ZeShiSpec? spec}) {
    final sp = spec ?? event.spec;
    final cell = chart[palace];
    final plus = <ZeShiFlag>[];
    final minus = <ZeShiFlag>[];
    final pe = palaceElement[palace]!;

    // 旺相：宮生門或比和；囚死：宮剋門。（門剋宮＝門迫另計）
    if (pe == door.element || _generates(pe, door.element)) {
      plus.add(ZeShiFlag.wangXiang);
    } else if (pe.overcomes(door.element)) {
      minus.add(ZeShiFlag.qiuSi);
    }
    if (cell.menPo) minus.add(ZeShiFlag.menPo);
    if (cell.kongWang) minus.add(ZeShiFlag.kongWang);
    if (chart.doorFuYin || chart.starFuYin) minus.add(ZeShiFlag.fuYin);
    if (chart.doorFanYin || chart.starFanYin) minus.add(ZeShiFlag.fanYin);
    if (cell.jiXing.isNotEmpty) minus.add(ZeShiFlag.jiXing);
    if (cell.ruMu.isNotEmpty) minus.add(ZeShiFlag.ruMu);

    if (sp.favoredStar != null && cell.stars.contains(sp.favoredStar)) plus.add(ZeShiFlag.favoredStar);
    if (cell.god == sp.favoredGod) {
      plus.add(ZeShiFlag.favoredGod);
    } else if (_goodGods.contains(cell.god)) {
      plus.add(ZeShiFlag.goodGod);
    } else if (_badGods.contains(cell.god)) {
      minus.add(ZeShiFlag.badGod);
    }

    // 吉格。
    if (cell.heavenStems.any((s) => s >= 1 && s <= 3)) plus.add(ZeShiFlag.sanQi);
    if (cell.heavenStems.contains(4) && cell.earthStems.contains(2)) plus.add(ZeShiFlag.qingLong);
    if (cell.heavenStems.contains(2) && cell.earthStems.contains(4)) plus.add(ZeShiFlag.feiNiao);
    for (final g in geJuOf(cell)) {
      (g.good ? plus : minus).add(_geJuFlag[g]!);
    }

    // 年命、日干：所落宮（天盤）逢吉門加分，逢空亡、入墓扣分。
    if (birth != null) {
      for (final stem in {birth.yearStem, birth.dayStem}) {
        final pc = chart.palaces.values.where((c) => c.palace != 5 && c.heavenStems.contains(stem));
        if (pc.isEmpty) continue;
        final c = pc.first;
        if (c.kongWang || c.ruMu.contains(stem)) {
          if (!minus.contains(ZeShiFlag.mingXiong)) minus.add(ZeShiFlag.mingXiong);
        } else if (c.door?.luck == Luck.good) {
          if (!plus.contains(ZeShiFlag.mingJi)) plus.add(ZeShiFlag.mingJi);
        }
      }
      if (birth.natalPalaces.contains(palace)) plus.add(ZeShiFlag.natalFit);
    }
    return (4 + plus.length - minus.length, [...plus, ...minus]);
  }

  /// 本五行是否生 [b]（木生火、火生土、土生金、金生水、水生木）。
  static bool _generates(Element a, Element b) => b.index == (a.index + 1) % 5;

  int _dayKey(DateTime utc, TimeSettings s) {
    final c = engine.calendar.wallTime(utc, s);
    return c.year * 10000 + c.month * 100 + c.day;
  }

  static const _geJuFlag = {
    GeJu.goodStar: ZeShiFlag.goodStar,
    GeJu.sanDun: ZeShiFlag.sanDun,
    GeJu.badStar: ZeShiFlag.badStar,
    GeJu.siXiong: ZeShiFlag.siXiong,
    GeJu.gengBing: ZeShiFlag.gengBing,
  };

  static const _goodGods = {God.zhiFu, God.taiYin, God.liuHe, God.jiuDi, God.jiuTian};
  static const _badGods = {God.baiHu, God.xuanWu, God.tengShe};
}

import '../engine/divination.dart' show stemElement, ElementCycle;
import '../engine/ganzhi.dart';
import '../engine/geju.dart';
import '../engine/qimen_types.dart';
import 'app_localizations.dart';
import 'terms.dart';

/// 依引擎列舉取 ARB 文字（ARB 不支援列舉，集中在這裡對照）。
extension QimenL10n on AppLocalizations {
  String luck(Luck l) => switch (l) { Luck.good => luckGood, Luck.neutral => luckNeutral, Luck.bad => luckBad };

  /// 宮位方位（洛書數 1–9）。
  String palaceDirection(int p) => switch (p) {
        1 => dirN,
        8 => dirNE,
        3 => dirE,
        4 => dirSE,
        9 => dirS,
        2 => dirSW,
        7 => dirW,
        6 => dirNW,
        _ => dirCenter,
      };

  String markHint(ChartMark m) => switch (m) {
        ChartMark.kongWang => markKongWang,
        ChartMark.horse => markHorse,
        ChartMark.menPo => markMenPo,
        ChartMark.jiXing => markJiXing,
        ChartMark.ruMu => markRuMu,
      };

  String elementName(Element e) => switch (e) {
        Element.wood => elementWood,
        Element.fire => elementFire,
        Element.earth => elementEarth,
        Element.metal => elementMetal,
        Element.water => elementWater,
      };

  /// 天干附五行：中、日文「庚（金）」，其他「庚 (Metal)」。
  String stemWithElement(int stem) {
    final e = elementName(stemElement(stem));
    final cjk = const {'zh', 'ja'}.contains(localeName.split('_').first);
    return cjk ? '${stemNames[stem]}（$e）' : '${stemNames[stem]} ($e)';
  }

  String stemsWithElement(List<int> stems) => stems.map(stemWithElement).join(' ');

  /// 天盤干與地盤干的五行生剋（只作說明，不參與吉凶評分）。
  String stemPairLine(int heaven, int earth) {
    final h = stemElement(heaven), e = stemElement(earth);
    final a = stemWithElement(heaven), b = stemWithElement(earth);
    if (h == e) return stemPairSame(a, b);
    if (e.generates(h)) return stemPairEarthFeeds(a, b);
    if (h.generates(e)) return stemPairHeavenFeeds(a, b);
    if (e.overcomes(h)) return stemPairEarthControls(a, b);
    return stemPairHeavenControls(a, b);
  }

  String stemGeJu(StemGeJu g) => switch (g) {
        StemGeJu.qingLongFanShou => zeshiFlagQingLong,
        StemGeJu.feiNiaoDieXue => zeshiFlagFeiNiao,
        StemGeJu.tianDun => gejuTianDun,
        StemGeJu.diDun => gejuDiDun,
        StemGeJu.renDun => gejuRenDun,
        StemGeJu.qingLongTaoZou => gejuQingLongTaoZou,
        StemGeJu.baiHuChangKuang => gejuBaiHuChangKuang,
        StemGeJu.zhuQueTouJiang => gejuZhuQueTouJiang,
        StemGeJu.tengSheYaoJiao => gejuTengSheYaoJiao,
        StemGeJu.taiBaiRuYing => gejuTaiBaiRuYing,
        StemGeJu.yingRuTaiBai => gejuYingRuTaiBai,
      };
}

import '../../engine/engine.dart';
import '../../l10n/l10n.dart';

/// 擇時擇日的顯示文字（介面文字一律經 ARB）。
class ZeShiText {
  ZeShiText._();

  static String event(AppLocalizations l, ZeShiEvent e) => switch (e) {
        ZeShiEvent.contract => l.zeshiEventContract,
        ZeShiEvent.opening => l.zeshiEventOpening,
        ZeShiEvent.interview => l.zeshiEventInterview,
        ZeShiEvent.dating => l.zeshiEventDating,
        ZeShiEvent.engagement => l.zeshiEventEngagement,
        ZeShiEvent.journey => l.zeshiEventJourney,
        ZeShiEvent.wedding => l.zeshiEventWedding,
        ZeShiEvent.moveIn => l.zeshiEventMoveIn,
        ZeShiEvent.groundbreaking => l.zeshiEventGroundbreaking,
        ZeShiEvent.purchase => l.zeshiEventPurchase,
        ZeShiEvent.wealth => l.zeshiEventWealth,
        ZeShiEvent.exam => l.zeshiEventExam,
        ZeShiEvent.medical => l.zeshiEventMedical,
        ZeShiEvent.negotiation => l.zeshiEventNegotiation,
        ZeShiEvent.meditation => l.zeshiEventMeditation,
        ZeShiEvent.business => l.zeshiEventBusiness,
        ZeShiEvent.message => l.zeshiEventMessage,
        ZeShiEvent.reconcile => l.zeshiEventReconcile,
        ZeShiEvent.visitElder => l.zeshiEventVisitElder,
        ZeShiEvent.compete => l.zeshiEventCompete,
        ZeShiEvent.debt => l.zeshiEventDebt,
        ZeShiEvent.publicity => l.zeshiEventPublicity,
        ZeShiEvent.custom => l.zeshiEventCustom,
      };

  static bool isPlus(ZeShiFlag f) => f.index <= ZeShiFlag.mingJi.index;

  static String flag(AppLocalizations l, ZeShiFlag f) => switch (f) {
        ZeShiFlag.wangXiang => l.zeshiFlagWangXiang,
        ZeShiFlag.goodGod => l.flagGoodGod,
        ZeShiFlag.favoredGod => l.zeshiFlagFavoredGod,
        ZeShiFlag.favoredStar => l.zeshiFlagFavoredStar,
        ZeShiFlag.sanQi => l.zeshiFlagSanQi,
        ZeShiFlag.qingLong => l.zeshiFlagQingLong,
        ZeShiFlag.feiNiao => l.zeshiFlagFeiNiao,
        ZeShiFlag.natalFit => l.zeshiFlagNatalFit,
        ZeShiFlag.mingJi => l.zeshiFlagMingJi,
        ZeShiFlag.qiuSi => l.zeshiFlagQiuSi,
        ZeShiFlag.menPo => l.flagMenPo,
        ZeShiFlag.kongWang => l.flagKongWang,
        ZeShiFlag.fuYin => l.flagFuYin,
        ZeShiFlag.fanYin => l.flagFanYin,
        ZeShiFlag.jiXing => l.flagJiXing,
        ZeShiFlag.ruMu => l.flagRuMu,
        ZeShiFlag.badGod => l.flagBadGod,
        ZeShiFlag.mingXiong => l.zeshiFlagMingXiong,
        ZeShiFlag.goodStar => l.flagGoodStar,
        ZeShiFlag.sanDun => l.flagSanDun,
        ZeShiFlag.badStar => l.flagBadStar,
        ZeShiFlag.siXiong => l.flagSiXiong,
        ZeShiFlag.gengBing => l.flagGengBing,
      };

  /// 例如「11/18（三）11:00–13:00 午時」（裝置當地時間）。
  static String when(AppLocalizations l, ZeShiSlot s) =>
      '${range(l, s.startUtc, s.endUtc)}  ${l.travelHourName(branchNames[s.chart.hour.branch])}';

  /// 例如「11/18（三）11:00–13:00」。
  static String range(AppLocalizations l, DateTime start, DateTime end) {
    String two(int n) => n.toString().padLeft(2, '0');
    final a = start.toLocal();
    final b = end.toLocal();
    final wd = l.zeshiWeekdays.split(',')[a.weekday - 1];
    return '${a.month}/${a.day}（$wd）${two(a.hour)}:${two(a.minute)}–${two(b.hour)}:${two(b.minute)}';
  }

  /// 多人共同擇時：每人一行的理由，例如「年命逢吉門・當天沖生年」；沒有特別加減分時為空字串。
  static String fit(AppLocalizations l, PersonFit p) =>
      [if (p.clash) l.jointClash, ...p.flags.map((f) => flag(l, f))].join(l.separator);
}

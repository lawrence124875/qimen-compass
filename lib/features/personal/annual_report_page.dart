import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/services.dart';
import '../../app/settings/app_settings.dart';
import '../../app/theme/app_theme.dart';
import '../../app/widgets/share_capture.dart';
import '../../app/widgets/share_card.dart';
import '../../engine/engine.dart' hide Element;
import '../../l10n/l10n.dart';
import '../../shared/premium/usage_gate.dart';
import '../../shared/widgets/result_card.dart';
import '../travel/travel_text.dart';
import 'profile.dart';

String _two(int n) => n.toString().padLeft(2, '0');
String _md(DateTime utc) {
  final d = utc.toLocal();
  return '${_two(d.month)}/${_two(d.day)}';
}

/// 年度運勢報告（立春換年）：全年總評與順月／留意月數免費；各方面、全年吉方、12 個月重點屬訂閱。
/// 入口用 [peekPremium]（feature `annual_report`）：免費版第一次完整體驗，之後詳解上鎖。
class AnnualReportPage extends StatefulWidget {
  const AnnualReportPage({super.key, this.locked = false, this.year});

  final bool locked;

  /// 預設顯示的年；null＝[AnnualReportEngine.defaultYear]。
  final int? year;

  static Future<void> open(BuildContext context, {int? year}) async {
    final access = await peekPremium(context, feature: 'annual_report');
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => AnnualReportPage(locked: access == PremiumAccess.titleOnly, year: year),
    ));
  }

  @override
  State<AnnualReportPage> createState() => _AnnualReportPageState();
}

class _AnnualReportPageState extends State<AnnualReportPage> {
  static const _engine = AnnualReportEngine();
  final _shareKey = GlobalKey();
  Profile? _profile;
  bool _loading = true;
  late bool _locked = widget.locked;
  late final int _thisYear = _engine.yearOf(DateTime.now());
  late int _year = widget.year ?? _engine.defaultYear(DateTime.now());

  /// 目前生日、年份、設定算出的報告；重建畫面時不重算。
  AnnualReport? _report;
  String _reportKey = '';

  @override
  void initState() {
    super.initState();
    Profile.load().then((p) {
      if (!mounted) return;
      setState(() {
        _profile = p;
        _loading = false;
      });
    });
  }

  AnnualReport? _build(Profile p) {
    final s = AppSettings.instance;
    final key = '$_year|${p.toJson()}|${s.chartKey}';
    if (key != _reportKey) {
      _reportKey = key;
      _report = _engine.build(p.birthInstant, _year, male: p.male, settingsAt: s.timeSettingsAt, method: s.juMethod);
    }
    return _report;
  }

  Future<void> _edit() async {
    final p = await editProfile(context, _profile);
    if (p != null && mounted) setState(() => _profile = p);
  }

  Future<void> _share() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    AppServices.of(context).analytics.log('qm_annual_share', {'year': _year, 'locked': _locked ? 1 : 0});
    try {
      await shareBoundary(_shareKey, text: '${l.appTitle}${l.separator}${l.annualYear('$_year')}', fileName: 'qimen_$_year.png');
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l.shareFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = _profile;
    final r = p == null ? null : _build(p);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.annualTitle),
        actions: [
          if (r != null) IconButton(icon: const Icon(Icons.ios_share), tooltip: l.homeShare, onPressed: _share),
          IconButton(icon: const Icon(Icons.edit_calendar_outlined), tooltip: l.profileTitle, onPressed: _edit),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : r == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(l.profileNeedBirth, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton(onPressed: _edit, child: Text(l.profileTitle)),
                      ]),
                    ),
                  )
                : Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: _body(context, r)),
                  ),
      ),
    );
  }

  static String _topicName(AppLocalizations l, NatalTopic t) => switch (t) {
        NatalTopic.career => l.reportCareer,
        NatalTopic.wealth => l.reportWealth,
        _ => l.reportLove,
      };

  static String _advice(AppLocalizations l, TravelLevel v) => switch (v) {
        TravelLevel.great => l.reportAdviceGreat,
        TravelLevel.good => l.reportAdviceGood,
        TravelLevel.neutral => l.reportAdviceNeutral,
        TravelLevel.minor => l.reportAdviceMinor,
        TravelLevel.blocked => l.reportAdviceBlocked,
      };

  static String _relation(AppLocalizations l, Relation? x) => switch (x) {
        null => l.reportRelSame,
        Relation.shengWo => l.reportRelShengWo,
        Relation.woSheng => l.reportRelWoSheng,
        Relation.keWo => l.reportRelKeWo,
        Relation.woKe => l.reportRelWoKe,
        Relation.biHe => l.reportRelBiHe,
      };

  /// 德文等長字等級加上大字時縮小，不擠掉左邊文字。
  Widget _badge(AppLocalizations l, TravelLevel v) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 140),
        child: FittedBox(fit: BoxFit.scaleDown, child: ToneBadge(tone: toneOfLevel(v), label: TravelText.level(l, v))),
      );

  Widget _body(BuildContext context, AnnualReport r) {
    final l = context.l10n;
    final lang = L10n.language;
    final qm = context.qm;
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: qm.textMuted);

    Widget section(String title, List<Widget> children, {String? hint}) => Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: serif(text.titleMedium).copyWith(color: qm.primary)),
              if (hint != null) Text(hint, style: muted),
              const SizedBox(height: 6),
              ...children,
            ]),
          ),
        );

    String dirs(List<DirectionVerdict> v) => v.map((x) => TravelText.direction(l, x.palace)).join(l.separator);
    final d = r.daYun;

    final details = <Widget>[
      section(l.annualFocus, hint: l.annualFocusHint, [
        for (final e in r.topics.entries)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(_topicName(l, e.key), style: text.bodyLarge)),
                _badge(l, e.value.verdict.level),
              ]),
              Text('${_advice(l, e.value.verdict.level)}${l.reportJoin}${_relation(l, e.value.relation)}'),
            ]),
          ),
      ]),
      section(l.annualDirs, hint: l.annualDirsHint, [
        Text(r.luckyDirs.isEmpty ? l.annualDirsNone : dirs(r.luckyDirs),
            style: r.luckyDirs.isEmpty ? null : serif(text.titleLarge).copyWith(color: qm.good)),
        if (r.avoidDirs.isNotEmpty) Text(l.annualAvoid(dirs(r.avoidDirs)), style: muted),
      ]),
      if (d != null)
        section(l.reportDaYun, [
          Row(children: [
            Expanded(child: Text('${d.pillar}・${l.reportDaYunRow('${d.startAge.round()}', '${d.startYear}')}', style: text.bodyLarge)),
            if (d.reading case final t?) _badge(l, t.verdict.level),
          ]),
          if (r.daYunChange) Text(l.annualDaYunChange),
        ]),
      section(l.annualMonths, hint: l.annualMonthsHint, [
        for (final m in r.months)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${_md(m.term.startUtc)}–${_md(m.endUtc)}${l.separator}${QimenTerms.solarTerm(m.term.index, lang)}',
                      style: text.bodyLarge),
                  Text(_advice(l, m.verdict.level)),
                  if (m.focus != null || m.luckyDir != null)
                    Text(
                        [
                          if (m.focus case final t?) l.annualMonthFocus(_topicName(l, t)),
                          if (m.luckyDir case final p?) l.annualMonthDir(TravelText.direction(l, p)),
                        ].join(l.separator),
                        style: muted),
                ]),
              ),
              const SizedBox(width: 8),
              _badge(l, m.verdict.level),
            ]),
          ),
      ]),
    ];

    return SingleChildScrollView(
      // 分享卡要先畫出來才能擷取，這頁不用會回收畫面外項目的 ListView
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
          child: SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [for (final y in [_thisYear, _thisYear + 1]) ButtonSegment(value: y, label: Text('$y'))],
            selected: {_year},
            onSelectionChanged: (v) => setState(() => _year = v.first),
          ),
        ),
        const SizedBox(height: 12),
        ShareCardFrame(boundaryKey: _shareKey, child: _shareContent(context, r)),
        const SizedBox(height: 12),
        if (_locked)
          LockedPreview(
            feature: 'annual_report',
            text: l.annualLocked,
            onUnlocked: () => setState(() => _locked = false),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: details),
          )
        else
          ...details,
        Text(l.homeDisclaimer, textAlign: TextAlign.center, style: muted),
      ]),
    );
  }

  /// 摘要（也是分享圖卡）：不放生日。上鎖時只有總評與月數。
  Widget _shareContent(BuildContext context, AnnualReport r) {
    final l = context.l10n;
    final qm = context.qm;
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: qm.textMuted);
    String months(List<AnnualMonth> m) =>
        m.isEmpty ? l.annualNone : m.map((x) => '${_md(x.term.startUtc)}–${_md(x.endUtc)}').join('\n');

    Widget block(String title, String value, Color color) => Expanded(
          child: Column(children: [
            Text(title, textAlign: TextAlign.center, style: muted),
            const SizedBox(height: 2),
            Text(value, textAlign: TextAlign.center, style: text.bodyMedium?.copyWith(color: color, fontWeight: FontWeight.w700)),
          ]),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(l.annualYear('${r.year} ${r.pillar}'), textAlign: TextAlign.center, style: serif(text.titleMedium)),
      Text('${_date(r.startUtc)} – ${_date(r.endUtc)}', textAlign: TextAlign.center, style: muted),
      const SizedBox(height: 12),
      Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: ToneBadge(tone: toneOfLevel(r.overall.level), label: TravelText.level(l, r.overall.level), large: true),
        ),
      ),
      const SizedBox(height: 8),
      Text(_advice(l, r.overall.level), textAlign: TextAlign.center, style: text.bodyLarge),
      const SizedBox(height: 4),
      Text(l.annualCounts(r.months.where((m) => m.good).length, r.months.where((m) => m.care).length),
          textAlign: TextAlign.center, style: muted),
      if (!_locked) ...[
        const SizedBox(height: 14),
        for (final e in r.topics.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Expanded(child: Text(_topicName(l, e.key), style: text.bodyLarge)),
              _badge(l, e.value.verdict.level),
            ]),
          ),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          block(l.annualBest, months(r.best()), qm.good),
          const SizedBox(width: 8),
          block(l.annualCare, months(r.care()), qm.bad),
        ]),
        if (r.luckyDirs.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(children: [
            block(l.annualDirs, r.luckyDirs.map((v) => TravelText.direction(l, v.palace)).join(l.separator), qm.primary),
          ]),
        ],
      ],
    ]);
  }

  static String _date(DateTime utc) => '${utc.toLocal().year}/${_md(utc)}';
}

/// 此刻頁的季節入口：立春前 45 天到立春後 25 天顯示；可收折成一行（這一年記住），不會消失。
class AnnualReportCard extends StatefulWidget {
  const AnnualReportCard({super.key, required this.now});

  final DateTime now;

  /// 沿用 1.13.0 按 ✕ 隱藏的鍵：以前隱藏過的人更新後會看到收折的一行。
  static String collapsedKey(int year) => 'qm_annual_card_hidden_$year';

  @override
  State<AnnualReportCard> createState() => _AnnualReportCardState();
}

class _AnnualReportCardState extends State<AnnualReportCard> {
  int? _year;
  bool _collapsed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(AnnualReportCard old) {
    super.didUpdateWidget(old);
    if (old.now.day != widget.now.day) _load();
  }

  Future<void> _load() async {
    final y = const AnnualReportEngine().seasonYear(widget.now);
    final collapsed = y != null && ((await SharedPreferences.getInstance()).getBool(AnnualReportCard.collapsedKey(y)) ?? false);
    if (mounted && (_year != y || _collapsed != collapsed)) {
      setState(() {
        _year = y;
        _collapsed = collapsed;
      });
    }
  }

  Future<void> _toggle(int y) async {
    final v = !_collapsed;
    setState(() => _collapsed = v);
    await (await SharedPreferences.getInstance()).setBool(AnnualReportCard.collapsedKey(y), v);
  }

  @override
  Widget build(BuildContext context) {
    final y = _year;
    if (y == null) return const SizedBox.shrink();
    final l = context.l10n;
    final m = MaterialLocalizations.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        dense: _collapsed,
        leading: Icon(Icons.auto_awesome_outlined, color: context.qm.primary),
        title: Text(l.annualYear('$y')),
        subtitle: _collapsed ? null : Text(l.annualSub),
        trailing: IconButton(
          icon: Icon(_collapsed ? Icons.expand_more : Icons.expand_less),
          tooltip: _collapsed ? m.collapsedIconTapHint : m.expandedIconTapHint,
          onPressed: () => _toggle(y),
        ),
        onTap: () => AnnualReportPage.open(context, year: y),
      ),
    );
  }
}

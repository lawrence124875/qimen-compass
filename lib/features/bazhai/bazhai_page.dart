import 'package:flutter/material.dart' hide Element;

import '../../app/settings/app_settings.dart';
import '../../app/theme/app_theme.dart';
import '../../engine/engine.dart';
import '../../l10n/l10n.dart';
import '../../shared/premium/usage_gate.dart';
import '../family/family_store.dart';
import '../personal/profile.dart';
import 'bazhai_content.dart';

/// 八宅命卦（HANDOFF §13）：我的命卦頁、說明頁、共用文字。

const _hans = {'生氣': '生气', '天醫': '天医', '禍害': '祸害', '絕命': '绝命'};

/// 盤面上的星名漢字（簡中轉簡體）。
String bzHanzi(BaZhaiStar s) => L10n.language == AppLanguages.zhHans ? (_hans[s.zh] ?? s.zh) : s.zh;

/// 卦名漢字（命卦、宅卦）。
String bzGuaHanzi(int kua) {
  final g = kuaNames[kua] ?? '';
  return L10n.language == AppLanguages.zhHans ? (g == '兌' ? '兑' : (g == '離' ? '离' : g)) : g;
}

extension BaZhaiL10n on AppLocalizations {
  String bzStarName(BaZhaiStar s) => switch (s) {
        BaZhaiStar.shengQi => bzStar0,
        BaZhaiStar.tianYi => bzStar1,
        BaZhaiStar.yanNian => bzStar2,
        BaZhaiStar.fuWei => bzStar3,
        BaZhaiStar.huoHai => bzStar4,
        BaZhaiStar.liuSha => bzStar5,
        BaZhaiStar.wuGui => bzStar6,
        BaZhaiStar.jueMing => bzStar7,
      };

  String bzStarShort(BaZhaiStar s) => switch (s) {
        BaZhaiStar.shengQi => bzShort0,
        BaZhaiStar.tianYi => bzShort1,
        BaZhaiStar.yanNian => bzShort2,
        BaZhaiStar.fuWei => bzShort3,
        BaZhaiStar.huoHai => bzShort4,
        BaZhaiStar.liuSha => bzShort5,
        BaZhaiStar.wuGui => bzShort6,
        BaZhaiStar.jueMing => bzShort7,
      };

  String bzGrade(BaZhaiStar s) => switch (s.grade) {
        0 => bzGrade0,
        1 => bzGrade1,
        2 => bzGrade2,
        3 => bzGrade3,
        4 => bzGrade4,
        _ => bzGrade5,
      };

  String bzGroup(int kua) => BaZhai.isEast(kua) ? bzEast : bzWest;

  String bzHouseGroup(int kua) => BaZhai.isEast(kua) ? bzEastHouse : bzWestHouse;

  /// 「生氣・東南」
  String bzAt(int kua, BaZhaiStar s) => '${bzStarName(s)}・${palaceDirection(BaZhai.palaceOf(kua, s))}';

  String bzAtList(int kua, List<BaZhaiStar> list) => [for (final s in list) bzAt(kua, s)].join(separator);
}

/// 看命卦的人（自己或家人）。[kua] 為 null 時缺生日或性別。
class BzPerson {
  const BzPerson({required this.id, required this.name, this.birth, this.male, this.isMe = false});

  final String id, name;
  final DateTime? birth;
  final bool? male;
  final bool isMe;

  int? get kua {
    final b = birth, m = male;
    if (b == null || m == null) return null;
    return BaZhai.kuaOf(b, male: m, settings: AppSettings.instance.timeSettingsAt(b));
  }
}

/// 自己＋家人。
Future<List<BzPerson>> loadBzPeople(String meName) async {
  final p = await Profile.load();
  final fam = await FamilyStore.load();
  return [
    BzPerson(id: 'me', name: meName, birth: p?.birthInstant, male: p?.male, isMe: true),
    for (final m in fam) BzPerson(id: m.id, name: m.name, birth: m.birthInstant, male: m.male),
  ];
}

/// 選人的一排 Chip；[locked] 時家人鎖住（家人命卦需訂閱）。
class BzPersonChips extends StatelessWidget {
  const BzPersonChips({super.key, required this.people, required this.selected, required this.onSelected});

  final List<BzPerson> people;
  final String selected;
  final ValueChanged<BzPerson> onSelected;

  @override
  Widget build(BuildContext context) {
    if (people.length < 2) return const SizedBox.shrink();
    return Wrap(spacing: 6, runSpacing: 6, children: [
      for (final p in people)
        ChoiceChip(label: Text(p.name), selected: p.id == selected, onSelected: (_) => onSelected(p)),
    ]);
  }
}

/// 缺生日或性別時的提示（不猜性別）。存檔後呼叫 [onChanged]。
class BzNeedProfile extends StatelessWidget {
  const BzNeedProfile({super.key, required this.person, required this.onChanged});

  final BzPerson person;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(person.birth == null ? l.bzNeedBirth : l.bzNeedGender(person.name)),
          const SizedBox(height: 8),
          if (person.isMe)
            OutlinedButton(
              onPressed: () async {
                final p = await Profile.load();
                if (!context.mounted) return;
                if (p == null) {
                  if (await editProfile(context, null) != null) onChanged();
                  return;
                }
                final g = await pickGender(context, p.male);
                if (g == null) return;
                await p.withGender(g).save();
                onChanged();
              },
              child: Text(person.birth == null ? l.profileTitle : l.profileGender),
            )
          else
            Text(l.bzSetInFamily, style: TextStyle(color: context.qm.textMuted)),
        ]),
      ),
    );
  }
}

/// 傳統信仰提醒（每頁底部）。
class BzDisclaimer extends StatelessWidget {
  const BzDisclaimer({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(context.l10n.bzDisclaimer,
            textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: context.qm.textMuted)),
      );
}

/// 八方表（依吉凶排序）；[details] 時每列附一句主事。
class BzTable extends StatelessWidget {
  const BzTable({super.key, required this.kua, this.details = true});

  final int kua;
  final bool details;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final qm = context.qm;
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l.bzTable, style: serif(text.titleMedium)),
          const SizedBox(height: 6),
          for (final s in BaZhaiStar.values)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 120,
                  child: Text(l.bzStarName(s), style: TextStyle(color: qm.luck(s.luck), fontWeight: FontWeight.w600)),
                ),
                SizedBox(width: 56, child: Text(l.palaceDirection(BaZhai.palaceOf(kua, s)))),
                Expanded(
                  child: Text(details ? '${l.bzGrade(s)}${l.separator}${l.bzStarShort(s)}' : l.bzGrade(s),
                      style: text.bodySmall?.copyWith(color: qm.textMuted)),
                ),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// 我的命卦：命卦、東西四命、最佳方位（免費）；八方詳解、擺設建議、家人命卦（訂閱，第一次完整體驗）。
class BaZhaiPage extends StatefulWidget {
  const BaZhaiPage({super.key, this.locked = false, this.memberId});

  final bool locked;

  /// 從家人盤進來時先選這位。
  final String? memberId;

  @override
  State<BaZhaiPage> createState() => _BaZhaiPageState();
}

class _BaZhaiPageState extends State<BaZhaiPage> {
  List<BzPerson>? _people;
  late String _sel = widget.memberId ?? 'me';
  late bool _locked = widget.locked;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_people == null) _load();
  }

  Future<void> _load() async {
    final list = await loadBzPeople(context.l10n.familyMe);
    if (mounted) setState(() => _people = list);
  }

  void _guide(int tab, int? kua) => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => BaZhaiGuidePage(kua: kua, locked: _locked, initialTab: tab, onUnlocked: () => setState(() => _locked = false))));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final qm = context.qm;
    final text = Theme.of(context).textTheme;
    final people = _people;
    final person = people?.where((p) => p.id == _sel).firstOrNull ?? people?.firstOrNull;
    final kua = person?.kua;
    final familyLocked = _locked && person != null && !person.isMe;
    return Scaffold(
      appBar: AppBar(title: Text(l.bzTitle), actions: [
        IconButton(icon: const Icon(Icons.menu_book_outlined), tooltip: l.bzGuide, onPressed: () => _guide(0, kua)),
      ]),
      body: SafeArea(
        child: people == null || person == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 24), children: [
                BzPersonChips(people: people, selected: person.id, onSelected: (p) => setState(() => _sel = p.id)),
                const SizedBox(height: 8),
                if (familyLocked)
                  PremiumLockCard(feature: 'bazhai', text: l.bzLocked, onUnlocked: () => setState(() => _locked = false))
                else if (kua == null)
                  BzNeedProfile(person: person, onChanged: _load)
                else ...[
                  Card(
                    color: qm.primary.withValues(alpha: 0.10),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l.bzKua(bzGuaHanzi(kua), '$kua'), style: serif(text.headlineSmall).copyWith(color: qm.primary)),
                        const SizedBox(height: 4),
                        Text(l.bzGroup(kua), style: text.titleMedium),
                        const SizedBox(height: 8),
                        Text(l.bzBest(l.bzAt(kua, BaZhaiStar.shengQi))),
                      ]),
                    ),
                  ),
                  BzTable(kua: kua, details: !_locked),
                  if (_locked)
                    PremiumLockCard(feature: 'bazhai', text: l.bzLocked, onUnlocked: () => setState(() => _locked = false))
                  else
                    _summary(context, kua),
                ],
                const SizedBox(height: 8),
                Card(
                  child: Column(children: [
                    ListTile(
                      leading: Icon(Icons.menu_book_outlined, color: qm.primary),
                      title: Text(l.bzTabLearn),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _guide(0, kua),
                    ),
                    ListTile(
                      leading: Icon(Icons.real_estate_agent_outlined, color: qm.primary),
                      title: Text(l.bzTabChoose),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _guide(1, kua),
                    ),
                    ListTile(
                      leading: Icon(Icons.chair_outlined, color: qm.primary),
                      title: Text(l.bzTabHome),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _guide(2, kua),
                    ),
                  ]),
                ),
                const BzDisclaimer(),
              ]),
      ),
    );
  }

  Widget _summary(BuildContext context, int kua) => Card(
        child: Padding(padding: const EdgeInsets.all(14), child: BzPersonalAdvice(kua: kua)),
      );
}

/// 依命卦列出大門、床、書桌、灶口、廁所灶座的方位（訂閱）。
class BzPersonalAdvice extends StatelessWidget {
  const BzPersonalAdvice({super.key, required this.kua});

  final int kua;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '$label  ', style: const TextStyle(fontWeight: FontWeight.w600)),
            TextSpan(text: value),
          ])),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(l.bzYourDirs, style: serif(text.titleMedium)),
      const SizedBox(height: 6),
      row(l.bzSumDoor, l.bzAtList(kua, const [BaZhaiStar.shengQi, BaZhaiStar.tianYi, BaZhaiStar.yanNian])),
      row(l.bzSumBed, l.bzAtList(kua, const [BaZhaiStar.tianYi, BaZhaiStar.yanNian])),
      row(l.bzSumDesk, l.bzAtList(kua, const [BaZhaiStar.fuWei, BaZhaiStar.shengQi])),
      row(l.bzSumStove, l.bzAt(kua, BaZhaiStar.tianYi)),
      row(l.bzSumToilet,
          l.bzAtList(kua, const [BaZhaiStar.jueMing, BaZhaiStar.wuGui, BaZhaiStar.liuSha, BaZhaiStar.huoHai])),
    ]);
  }
}

/// 八宅說明與建議：認識八宅｜選房子｜現有房子（後兩頁訂閱）。
class BaZhaiGuidePage extends StatefulWidget {
  const BaZhaiGuidePage({super.key, this.kua, this.locked = false, this.initialTab = 0, this.onUnlocked});

  final int? kua;
  final bool locked;
  final int initialTab;
  final VoidCallback? onUnlocked;

  @override
  State<BaZhaiGuidePage> createState() => _BaZhaiGuidePageState();
}

class _BaZhaiGuidePageState extends State<BaZhaiGuidePage> {
  BaZhaiContent? _c;
  bool _loaded = false;
  late bool _locked = widget.locked;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      BaZhaiContent.load(L10n.language).then((c) {
        if (mounted) setState(() => _c = c);
      });
    }
  }

  void _unlock() {
    setState(() => _locked = false);
    widget.onUnlocked?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTab.clamp(0, 2),
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.bzGuide),
          bottom: TabBar(tabs: [Tab(text: l.bzTabLearn), Tab(text: l.bzTabChoose), Tab(text: l.bzTabHome)]),
        ),
        body: SafeArea(
          child: TabBarView(children: [
            _learn(context),
            _advice(context, _c?.choose ?? const []),
            _advice(context, _c?.home ?? const []),
          ]),
        ),
      ),
    );
  }

  Widget _h(BuildContext context, String s) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(s, style: serif(Theme.of(context).textTheme.titleMedium).copyWith(color: context.qm.primary)),
      );

  Widget _p(String s) => Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(s));

  Widget _learn(BuildContext context) {
    final l = context.l10n;
    final c = _c;
    final qm = context.qm;
    final text = Theme.of(context).textTheme;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
      _h(context, l.bzWhatKua),
      for (final s in c?.kua ?? const <String>[]) _p(s),
      _h(context, l.bzWhatGroup),
      for (final s in c?.group ?? const <String>[]) _p(s),
      _h(context, l.bzTable),
      for (final s in BaZhaiStar.values)
        Card(
          margin: const EdgeInsets.only(bottom: 6),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  widget.kua == null
                      ? '${l.bzStarName(s)}（${l.bzGrade(s)}）'
                      : '${l.bzAt(widget.kua!, s)}（${l.bzGrade(s)}）',
                  style: TextStyle(color: qm.luck(s.luck), fontWeight: FontWeight.w600)),
              Text(c?.star(s.zh, 'main') ?? l.bzStarShort(s)),
              if (!_locked && c?.star(s.zh, 'fit') != null) Text('${l.bzFit}：${c!.star(s.zh, 'fit')}', style: text.bodySmall),
              if (!_locked && c?.star(s.zh, 'avoid') != null)
                Text('${l.bzAvoid}：${c!.star(s.zh, 'avoid')}', style: text.bodySmall?.copyWith(color: qm.textMuted)),
            ]),
          ),
        ),
      if (_locked) PremiumLockCard(feature: 'bazhai', text: l.bzLocked, onUnlocked: _unlock),
      if ((c?.badUse ?? '').isNotEmpty) ...[_h(context, l.bzBadUse), _p(c!.badUse)],
      _h(context, l.bzVsTitle),
      for (final s in c?.vs ?? const <String>[]) _p(s),
      if (c == null) _p(l.bzVsShort),
      _h(context, l.bzFaq),
      for (final (q, a) in c?.faq ?? const <(String, String)>[])
        ExpansionTile(tilePadding: EdgeInsets.zero, title: Text(q), childrenPadding: const EdgeInsets.only(bottom: 8), children: [
          Align(alignment: AlignmentDirectional.centerStart, child: Text(a)),
        ]),
      const BzDisclaimer(),
    ]);
  }

  Widget _advice(BuildContext context, List<(String, String)> items) {
    final l = context.l10n;
    final kua = widget.kua;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
      if (_locked)
        PremiumLockCard(feature: 'bazhai', text: l.bzLocked, onUnlocked: _unlock)
      else ...[
        if (kua != null) Card(child: Padding(padding: const EdgeInsets.all(14), child: BzPersonalAdvice(kua: kua))),
        for (final (h, p) in items) ...[_h(context, h), _p(p)],
      ],
      const BzDisclaimer(),
    ]);
  }
}

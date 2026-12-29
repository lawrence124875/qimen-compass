import 'package:flutter/material.dart';

import '../../app/services.dart';
import '../../app/theme/app_theme.dart';
import '../../core/records/monthly_review.dart';
import '../../core/records/record_store.dart';
import '../../l10n/l10n.dart';
import '../../shared/premium/usage_gate.dart';
import '../../shared/widgets/result_card.dart';
import '../divination/divination_content.dart';
import '../reminders/monthly_review_reminder.dart';
import 'record_detail_page.dart';
import 'record_list_page.dart';

/// 每月應驗回顧：則數與待填清單免費；符合率、各類比較、與上月對照屬訂閱（同應驗統計，HANDOFF §10）。
class MonthlyReviewPage extends StatefulWidget {
  const MonthlyReviewPage({super.key, this.locked});

  /// null＝由頁面自己判斷（點通知進來，沒有經過 [open]）。
  final bool? locked;

  /// 免費版完整體驗一次；一則回饋都沒有時沒東西可看，不算用掉。
  static Future<void> open(BuildContext context) async {
    final s = AppServices.of(context);
    var locked = false;
    if (s.isPremium || (await s.records.all()).any((r) => r.hasOutcome)) {
      if (!context.mounted) return;
      locked = await peekPremium(context, feature: 'monthly_review') == PremiumAccess.titleOnly;
    }
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MonthlyReviewPage(locked: locked)));
  }

  @override
  State<MonthlyReviewPage> createState() => _MonthlyReviewPageState();
}

class _MonthlyReviewPageState extends State<MonthlyReviewPage> {
  late bool? _locked = widget.locked;
  late DateTime _month;
  DivinationText? _text;
  bool _remind = true;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    // 月初先看剛過完的上個月
    final now = DateTime.now();
    _month = DateTime(now.year, now.day <= 7 ? now.month - 1 : now.month);
    DivinationContent.load(L10n.language).then((c) {
      if (mounted) setState(() => _text = c?.text);
    });
    MonthlyReviewReminder.enabled().then((v) {
      if (mounted) setState(() => _remind = v);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (_locked == null) _resolve(AppServices.of(context));
  }

  Future<void> _resolve(Services s) async {
    var locked = false;
    if (!s.isPremium && (await s.records.all()).any((r) => r.hasOutcome)) {
      locked = !s.limits.premiumPreviewOnce || await s.previews.used('monthly_review');
      if (!locked) await s.previews.markUsed('monthly_review');
    }
    if (mounted) setState(() => _locked = locked);
  }

  String _group(AppLocalizations l, String g) {
    final i = g.indexOf(':');
    final id = g.substring(i + 1);
    if (g.startsWith('div:')) return _text?.topicName(id) ?? l.recordKindDivination;
    return recordKindLabel(l, RecordKind.values.asNameMap()[id] ?? RecordKind.other);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = AppServices.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.reviewTitle)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ValueListenableBuilder<int>(
              valueListenable: s.records.changes,
              builder: (context, _, __) => FutureBuilder<List<QimenRecord>>(
                future: s.records.all(),
                builder: (context, snap) {
                  final all = snap.data;
                  if (all == null || _locked == null) return const Center(child: CircularProgressIndicator());
                  return _body(context, s, all);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, Services s, List<QimenRecord> all) {
    final l = context.l10n;
    final qm = context.qm;
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: qm.textMuted);
    final now = DateTime.now();
    final v = MonthlyReview.of(all, _month, now);
    final prev = MonthlyReview.of(all, DateTime(_month.year, _month.month - 1), now);
    final isLast = _month.year == now.year && _month.month == now.month;
    final first = all.isEmpty ? now : all.last.createdAt; // all() 新到舊
    final isFirst = !DateTime(first.year, first.month).isBefore(_month);
    // 免費版較早的紀錄在列表上鎖，這裡也不列出
    final cutoff = now.subtract(Duration(days: s.limits.recordDays));
    final open = v.pending.where((r) => s.isPremium || !r.createdAt.isBefore(cutoff)).toList();
    final hidden = v.pending.length - open.length;

    Widget bar(String label, ReviewTally t) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(label, style: text.bodyLarge)),
              Text('${t.rate}%', style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                  value: t.rate! / 100, minHeight: 8, color: qm.primary, backgroundColor: qm.textMuted.withValues(alpha: 0.2)),
            ),
            const SizedBox(height: 2),
            Text(l.recordStats(t.judged, t.matched, t.partly, t.notMatched), style: muted),
          ]),
        );

    Widget card(List<Widget> children) => Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        );

    final best = v.best;
    final stats = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (v.all.rate case final rate?)
        card([
          Text(l.reviewRate, style: serif(text.titleMedium).copyWith(color: qm.primary)),
          Text('$rate%', style: serif(text.displaySmall).copyWith(color: qm.text, fontWeight: FontWeight.w700)),
          if (prev.all.rate case final p?) Text(l.reviewPrev(p)),
          if (best != null) Text(l.reviewBest(_group(l, best.$1), best.$2.rate!)),
          const SizedBox(height: 4),
          Text(l.reviewRateHint, style: muted),
        ]),
      if (v.groups.isNotEmpty)
        card([
          Text(l.reviewByKind, style: serif(text.titleMedium).copyWith(color: qm.primary)),
          for (final (g, t) in v.groups) bar(_group(l, g), t),
          if (best == null) ...[
            const SizedBox(height: 8),
            Text(l.reviewNeedMore(MonthlyReview.minForRank), style: muted),
          ],
        ]),
    ]);

    return ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 16), children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(
          icon: const Icon(Icons.chevron_left),
          tooltip: MaterialLocalizations.of(context).previousMonthTooltip,
          onPressed: isFirst ? null : () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
        ),
        Text('${_month.year}/${_month.month.toString().padLeft(2, '0')}', style: serif(text.titleLarge)),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          tooltip: MaterialLocalizations.of(context).nextMonthTooltip,
          onPressed: isLast ? null : () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
        ),
      ]),
      if (v.records.isEmpty)
        EmptyState(icon: Icons.event_note_outlined, text: l.reviewEmpty)
      else ...[
        Text(l.reviewCount(v.records.length, v.all.judged), textAlign: TextAlign.center),
        const SizedBox(height: 8),
        if (v.all.judged > 0)
          if (_locked!)
            LockedPreview(
              feature: 'monthly_review',
              text: l.reviewLocked,
              onUnlocked: () => setState(() => _locked = false),
              child: stats,
            )
          else
            stats,
        if (v.pending.isNotEmpty)
          card([
            Text(l.reviewPending(v.pending.length), style: serif(text.titleMedium).copyWith(color: qm.primary)),
            Text(l.reviewPendingHint, style: muted),
            for (final r in open)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(r.title.isEmpty ? r.summary : r.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text('${recordKindLabel(l, r.kind)}${l.separator}${formatRecordTime(r.chartAt)}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => RecordDetailPage(record: r))),
              ),
            if (hidden > 0) Text(l.recordLocked(s.limits.recordDays), style: muted),
          ]),
      ],
      SwitchListTile(
        title: Text(l.reviewReminder),
        value: _remind,
        onChanged: (on) async {
          setState(() => _remind = on);
          await MonthlyReviewReminder.set(on);
        },
      ),
    ]);
  }
}

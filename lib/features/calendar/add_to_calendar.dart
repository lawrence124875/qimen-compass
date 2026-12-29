import 'dart:io';

import 'package:add_2_calendar/add_2_calendar.dart' as cal;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/services.dart';
import '../../app/theme/app_theme.dart';
import '../../l10n/l10n.dart';
import '../../services/notifications.dart';
import '../../services/notify_permission.dart';
import '../../shared/widgets/qm_sheet.dart';
import '../zeshi/zeshi_text.dart';
import 'ics.dart';

export 'ics.dart' show CalendarEntry;

/// 使用者自己選的吉時提醒（id 1500–1549），由 App 通知。Android 的行事曆 intent 不能帶提醒時間，所以不靠行事曆。
/// 同一個時段、同一件事只留一則；不跟著每日重排，改排盤設定也不會動到。
class SlotReminders {
  SlotReminders._();

  static const idFrom = 1500, idTo = 1549;
  static const channelId = 'qm_slot';

  /// 提前幾分鐘的選項；0＝不提醒。
  static const leads = [0, 15, 60, 1440];

  static String payloadOf(CalendarEntry e) => 'slot/${e.startUtc.millisecondsSinceEpoch}/${e.title}';

  /// 現在還來得及的選項（留 1 分鐘給系統排程）。
  static List<int> available(DateTime startUtc, DateTime now) =>
      [for (final m in leads) if (m == 0 || startUtc.subtract(Duration(minutes: m + 1)).isAfter(now)) m];

  /// 預設選上次用的；來不及時改用較短的一個，都來不及就不提醒。
  static int initial(int preferred, List<int> available) =>
      available.lastWhere((m) => m <= preferred, orElse: () => 0);

  static Future<bool> isSet(CalendarEntry e) async => (await Notifications.pending(idFrom, idTo)).containsValue(payloadOf(e));

  static Future<void> cancel(CalendarEntry e) => Notifications.cancelRange(idFrom, idTo, payload: payloadOf(e));

  /// 排一則；id 用完時回傳 false。
  static Future<bool> set(CalendarEntry e, int minutes, AppLocalizations l) async {
    await cancel(e);
    final used = await Notifications.pending(idFrom, idTo);
    for (var id = idFrom; id <= idTo; id++) {
      if (used.containsKey(id)) continue;
      await Notifications.schedule(
        id: id,
        title: e.title,
        body: '${ZeShiText.range(l, e.startUtc, e.endUtc)}\n${e.body}',
        atUtc: e.startUtc.subtract(Duration(minutes: minutes)),
        channelId: channelId,
        channelName: l.calChannel,
        payload: payloadOf(e),
      );
      return true;
    }
    return false;
  }
}

enum _Action { add, share, unremind }

const _kLead = 'qm_cal_lead';

/// 「加入行事曆」面板：選提醒 → 開手機行事曆，或把行事曆檔傳給家人。各功能的吉時共用。
/// 不要求行事曆權限（Android 用新增行程的 intent，由使用者在行事曆裡按儲存）。
Future<void> showAddToCalendar(BuildContext context, CalendarEntry entry, {required String source}) async {
  final prefs = await SharedPreferences.getInstance();
  var hasReminder = false;
  try {
    hasReminder = await SlotReminders.isSet(entry);
  } catch (_) {}
  if (!context.mounted) return;
  final l = context.l10n;
  final analytics = AppServices.of(context).analytics;
  final options = SlotReminders.available(entry.startUtc, DateTime.now().toUtc());
  final picked = await showQmSheet<(_Action, int)>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _CalendarSheet(
      entry: entry,
      options: options,
      initial: SlotReminders.initial(prefs.getInt(_kLead) ?? 60, options),
      hasReminder: hasReminder,
    ),
  );
  if (picked == null || !context.mounted) return;
  final (action, lead) = picked;
  final messenger = ScaffoldMessenger.of(context);
  void snack(String text) => messenger.showSnackBar(SnackBar(content: Text(text)));

  if (action == _Action.unremind) {
    await SlotReminders.cancel(entry);
    snack(l.calRemindOff);
    return;
  }
  // 時間不夠而少掉的選項不改掉使用者平常的習慣
  if (options.length == SlotReminders.leads.length) await prefs.setInt(_kLead, lead);
  if (!context.mounted) return;
  if (action == _Action.share) {
    analytics.log('qm_calendar', {'source': source, 'action': 'share', 'lead': lead});
    return _share(context, entry, lead);
  }
  if (lead > 0 && await ensureNotifyPermission(context)) {
    try {
      if (await SlotReminders.set(entry, lead, l)) snack(l.calRemindOn(calLeadText(l, lead)));
    } catch (_) {}
  }
  var ok = false;
  try {
    ok = await cal.Add2Calendar.addEvent2Cal(
        cal.Event(title: entry.title, description: entry.body, startDate: entry.startUtc.toLocal(), endDate: entry.endUtc.toLocal()));
  } catch (_) {}
  analytics.log('qm_calendar', {'source': source, 'action': ok ? 'add' : 'add_failed', 'lead': lead});
  // iOS 使用者自己按取消也會回傳 false，不當成錯誤
  if (!ok && Platform.isAndroid) snack(l.calNoApp);
}

Future<void> _share(BuildContext context, CalendarEntry entry, int lead) async {
  final l = context.l10n;
  final box = context.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size; // iPad 需要
  final messenger = ScaffoldMessenger.of(context);
  try {
    final d = entry.startUtc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final file = File('${(await getTemporaryDirectory()).path}/qimen-${d.year}${two(d.month)}${two(d.day)}-${two(d.hour)}${two(d.minute)}.ics');
    await file.writeAsString(buildIcs(entry, remindMinutes: lead == 0 ? null : lead, now: DateTime.now()));
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'text/calendar')],
      subject: entry.title,
      text: '${entry.title}\n${ZeShiText.range(l, entry.startUtc, entry.endUtc)}\n${entry.body}',
      sharePositionOrigin: origin,
    ));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l.shareFailed)));
  }
}

String calLeadText(AppLocalizations l, int minutes) => switch (minutes) {
      0 => l.recordRemindNone,
      15 => l.calLead15,
      60 => l.calLead60,
      _ => l.calLeadDay,
    };

class _CalendarSheet extends StatefulWidget {
  const _CalendarSheet({required this.entry, required this.options, required this.initial, required this.hasReminder});

  final CalendarEntry entry;
  final List<int> options;
  final int initial;
  final bool hasReminder;

  @override
  State<_CalendarSheet> createState() => _CalendarSheetState();
}

class _CalendarSheetState extends State<_CalendarSheet> {
  late int _lead = widget.initial;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final t = Theme.of(context).textTheme;
    final e = widget.entry;
    void done(_Action a) => Navigator.pop(context, (a, _lead));
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(e.title, style: t.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text('${ZeShiText.range(l, e.startUtc, e.endUtc)}\n${e.body}', style: t.bodyMedium, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Text(l.calRemindLabel, style: t.titleSmall),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final m in widget.options)
              ChoiceChip(label: Text(calLeadText(l, m)), selected: m == _lead, onSelected: (_) => setState(() => _lead = m)),
          ]),
          const SizedBox(height: 4),
          Text(l.calRemindHint, style: t.bodySmall?.copyWith(color: context.qm.textMuted)),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.event_available_outlined),
            label: Text(l.zeshiAddCalendar),
            onPressed: () => done(_Action.add),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(icon: const Icon(Icons.share_outlined), label: Text(l.calShare), onPressed: () => done(_Action.share)),
          if (widget.hasReminder) TextButton(onPressed: () => done(_Action.unremind), child: Text(l.calRemindCancel)),
        ]),
      ),
    );
  }
}

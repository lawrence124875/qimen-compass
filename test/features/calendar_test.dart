import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/app/services.dart';
import 'package:qimen_compass/app/settings/app_settings.dart';
import 'package:qimen_compass/app/theme/app_theme.dart';
import 'package:qimen_compass/features/calendar/add_to_calendar.dart';
import 'package:qimen_compass/features/calendar/ics.dart';
import 'package:qimen_compass/features/family/family_store.dart';
import 'package:qimen_compass/features/zeshi/zeshi_page.dart';
import 'package:qimen_compass/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final entry = CalendarEntry(
    title: '結婚吉時; A, B',
    body: '南方・休門（吉）\n參與：${List.filled(20, '小明').join('、')}',
    startUtc: DateTime.utc(2027, 1, 3, 3),
    endUtc: DateTime.utc(2027, 1, 3, 5),
  );

  test('.ics：UTC 時間、跳脫字元、折行不超過 75 位元組、提醒', () {
    final ics = buildIcs(entry, remindMinutes: 60, now: DateTime.utc(2026, 12, 29));
    expect(ics, contains('DTSTART:20270103T030000Z\r\n'));
    expect(ics, contains('DTEND:20270103T050000Z\r\n'));
    expect(ics, contains(r'SUMMARY:結婚吉時\; A\, B'));
    expect(ics, contains('TRIGGER:-PT60M'));
    for (final line in ics.split('\r\n')) {
      expect(utf8.encode(line).length, lessThanOrEqualTo(75));
    }
    expect(ics.replaceAll('\r\n ', ''), contains(r'吉）\n參與：小明'));
    expect(buildIcs(entry, now: DateTime.utc(2026, 12, 29)), isNot(contains('VALARM')));
  });

  test('提醒選項：來不及的不列，預設退到較短的', () {
    final now = DateTime.utc(2027, 1, 3, 2, 30); // 開始前 30 分鐘
    final a = SlotReminders.available(entry.startUtc, now);
    expect(a, [0, 15]);
    expect(SlotReminders.initial(60, a), 15);
    expect(SlotReminders.initial(0, a), 0);
    expect(SlotReminders.available(entry.startUtc, entry.startUtc), [0]);
    expect(SlotReminders.available(entry.startUtc, DateTime.utc(2026, 12, 1)), SlotReminders.leads);
  });

  testWidgets('擇時頁：選家人後每個時段列出每位參與者，可開加入行事曆面板', (tester) async {
    SharedPreferences.setMockInitialValues({'qm_zeshi_intro_seen': true, 'qm_birth_date': '1990-05-06'});
    await AppSettings.instance.load();
    await FamilyStore.save([FamilyMember(id: 'f1', name: '小美', birthDate: DateTime(1992, 3, 4))]);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.allMessagesHandler = (channel, handler, message) async => handler != null || channel.startsWith('flutter/')
        ? await handler?.call(message)
        : const StandardMethodCodec().encodeSuccessEnvelope(null);
    addTearDown(() => messenger.allMessagesHandler = null);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 4000);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(AppServices(services: Services(), child: MaterialApp(
      theme: AppTheme.of(Brightness.dark),
      locale: const Locale('zh'),
      supportedLocales: const [Locale('zh'), Locale('en')],
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: const ZeShiPage(joint: true),
    )));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, '小美')).selected, isTrue);
    final cards = find.byIcon(Icons.event_available_outlined);
    expect(cards, findsNWidgets(5));
    // 5 張卡片各列一次＋選項一次；「我」也算在內
    expect(find.text('小美'), findsNWidgets(6));
    expect(find.text('我'), findsNWidgets(5));

    await tester.tap(cards.first);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('傳給家人（行事曆檔）'), findsOneWidget);
    expect(find.textContaining('參與：我、小美'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}

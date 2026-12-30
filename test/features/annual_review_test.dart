import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/app/pages/me_page.dart';
import 'package:qimen_compass/app/services.dart';
import 'package:qimen_compass/app/settings/app_settings.dart';
import 'package:qimen_compass/app/theme/app_theme.dart';
import 'package:qimen_compass/core/records/record_store.dart';
import 'package:qimen_compass/features/personal/annual_report_page.dart';
import 'package:qimen_compass/features/records/monthly_review_page.dart';
import 'package:qimen_compass/features/reminders/monthly_review_reminder.dart';
import 'package:qimen_compass/l10n/l10n.dart';
import 'package:qimen_compass/shared/widgets/result_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 年度運勢報告、每月應驗回顧：上鎖與未上鎖都排得下（窄螢幕、大字、長文字語言），上鎖時不露出詳解。
void main() {
  // 用真字型量寬度；測試預設字型每個字母都是方塊，長文字語言會誤報
  setUpAll(() async {
    for (final f in ['QmSans', 'QmSerif']) {
      final l = FontLoader(f);
      for (final w in ['Regular', 'Bold']) {
        l.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$f-$w.otf').readAsBytesSync())));
      }
      await l.load();
    }
    await (FontLoader('QmFbAR')..addFont(Future.value(ByteData.sublistView(File('assets/fonts/QmFbAR-Regular.ttf').readAsBytesSync())))).load();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({'qm_birth_date': '1990-05-20', 'qm_birth_time': 600, 'qm_gender': 'm'});
    await AppSettings.instance.load();
  });

  Future<void> pump(WidgetTester tester, Widget page, {Services? s, Locale locale = const Locale('zh')}) async {
    tester.view.physicalSize = const Size(360 * 3, 760 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(AppServices(
      services: s ?? Services(),
      child: MaterialApp(
        theme: AppTheme.of(Brightness.dark),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: page,
      ),
    ));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  for (final code in ['zh', 'de', 'ar']) {
    testWidgets('年度報告完整版（$code）', (tester) async {
      await pump(tester, const AnnualReportPage(year: 2027), locale: Locale(code));
      final l = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
      expect(find.text(l.annualMonths), findsOneWidget);
      expect(find.byType(LockedPreview), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('年度報告上鎖：只有總評與月數，圖卡不含各方面等級', (tester) async {
    await pump(tester, const AnnualReportPage(year: 2027, locked: true));
    expect(find.textContaining('順月'), findsOneWidget);
    expect(find.byType(LockedPreview), findsOneWidget);
    expect(find.text('較順的月份'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('年度卡片可收折成一行、記住狀態、再展開；隔年預設展開', (tester) async {
    const sub = '全年重點、12 個月起伏與吉方';
    Future<void> show(int year) async {
      await tester.pumpWidget(const SizedBox());
      await pump(tester, Scaffold(body: AnnualReportCard(now: DateTime.utc(year, 1, 10))));
      expect(find.text('$year 年度運勢'), findsOneWidget);
    }

    await show(2027);
    expect(find.text(sub), findsOneWidget);
    await tester.tap(find.byIcon(Icons.expand_less));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(sub), findsNothing);
    await show(2027);
    expect(find.text(sub), findsNothing);
    await show(2028);
    expect(find.text(sub), findsOneWidget);
    await show(2027);
    await tester.tap(find.byIcon(Icons.expand_more));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(sub), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('「我的」有年度運勢報告的固定入口', (tester) async {
    await pump(tester, const MePage());
    expect(find.text('年度運勢報告'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  Services withRecords() {
    final s = Services();
    final now = DateTime.now();
    // 頁面月初看上個月，其他日子看當月
    final m = DateTime(now.year, now.day <= 7 ? now.month - 1 : now.month, 1);
    for (var i = 0; i < 5; i++) {
      s.records.save(QimenRecord(
        id: '$i',
        createdAt: m.add(Duration(minutes: i)),
        kind: RecordKind.zeshi,
        chartAt: m,
        summary: '紀錄 $i',
        outcome: i == 4 ? null : (i == 0 ? RecordOutcome.notMatched : RecordOutcome.matched),
      ));
    }
    return s;
  }

  testWidgets('每月回顧：符合率、分類與待填', (tester) async {
    await pump(tester, const MonthlyReviewPage(locked: false), s: withRecords());
    expect(find.text('75%'), findsNWidgets(2));
    expect(find.textContaining('最符合的一類'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('還沒填結果：1 則'), 200);
    expect(tester.takeException(), isNull);
  });

  testWidgets('每月回顧從通知進來：第一次完整、之後上鎖', (tester) async {
    final s = withRecords();
    await pump(tester, const MonthlyReviewPage(), s: s);
    expect(find.byType(LockedPreview), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await pump(tester, const MonthlyReviewPage(), s: s);
    expect(find.byType(LockedPreview), findsOneWidget);
  });

  test('月初提醒：1 日 20:00 前算當天，之後排下個月；上個月有紀錄才發', () {
    expect(MonthlyReviewReminder.nextAt(DateTime(2027, 1, 1, 9)), DateTime(2027, 1, 1, 20));
    expect(MonthlyReviewReminder.nextAt(DateTime(2026, 12, 29)), DateTime(2027, 1, 1, 20));
    final r = QimenRecord(id: 'a', createdAt: DateTime(2026, 12, 3), kind: RecordKind.chart, chartAt: DateTime(2026, 12, 3), summary: '');
    expect(MonthlyReviewReminder.hasRecords([r], DateTime(2027, 1, 1, 20)), isTrue);
    expect(MonthlyReviewReminder.hasRecords([r], DateTime(2027, 2, 1, 20)), isFalse);
  });
}

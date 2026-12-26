import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/app/theme/app_theme.dart';
import 'package:qimen_compass/app/widgets/chart_board.dart';
import 'package:qimen_compass/engine/engine.dart' hide Element;
import 'package:qimen_compass/l10n/l10n.dart';

Widget _wrap(Widget child, Brightness b, {Locale locale = const Locale('zh')}) => MaterialApp(
      theme: AppTheme.of(b),
      locale: locale,
      supportedLocales: const [Locale('zh'), Locale('en')],
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: Center(child: SizedBox(width: 360, child: child))),
    );

void main() {
  final chart = const ShiJiaEngine().compute(DateTime.utc(2026, 11, 17, 4), settings: const TimeSettings());

  for (final b in Brightness.values) {
    testWidgets('九宮格：八宮＋中宮都畫出（$b）', (tester) async {
      await tester.pumpWidget(_wrap(ChartBoard(chart: chart), b));
      expect(find.byType(PalaceCell), findsNWidgets(8));
      for (final p in const [1, 2, 3, 4, 6, 7, 8, 9]) {
        expect(find.text('${palaceNames[p]}$p'), findsOneWidget);
      }
      expect(find.text('${chart.dun.zh}${chart.ju}局'), findsOneWidget);
      // 八門都在盤上
      for (final d in Door.values) {
        expect(find.text(d.zh), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('點宮位開啟詳情（英文介面含拼音）', (tester) async {
    L10n.language = AppLanguages.en;
    await tester.pumpWidget(_wrap(ChartBoard(chart: chart), Brightness.dark, locale: const Locale('en')));
    final p = chart.palaceOfDoor(Door.kai);
    await tester.tap(find.text('${palaceNames[p]}$p'));
    await tester.pumpAndSettle();
    expect(find.byType(PalaceDetail), findsOneWidget);
    expect(find.textContaining('Kāi Mén'), findsOneWidget);
    // 右上角關閉鍵（使用者要求每個彈窗都能關）
    // 只有一條拖曳把手（主題的把手要關掉）
    expect(tester.widget<BottomSheet>(find.byType(BottomSheet)).showDragHandle, isNot(true));
    // ✕ 在右上角，不是疊在中間的把手上
    expect(tester.getCenter(find.byIcon(Icons.close)).dx, greaterThan(tester.view.physicalSize.width / tester.view.devicePixelRatio * 0.75));
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(PalaceDetail), findsNothing);
    L10n.language = AppLanguages.zhHant;
  });

  testWidgets('宮位詳情標天干五行與天地盤生剋', (tester) async {
    final l = lookupAppLocalizations(const Locale('zh'));
    expect(l.stemWithElement(6), '庚（金）');
    expect(l.stemPairLine(6, 2), '天盤 庚（金） 受地盤 丙（火） 所剋');
    expect(l.stemPairLine(2, 6), '天盤 丙（火） 剋地盤 庚（金）');
    expect(l.stemPairLine(2, 1), '天盤 丙（火） 受地盤 乙（木） 所生');
    expect(l.stemPairLine(1, 2), '天盤 乙（木） 生地盤 丙（火）');
    expect(l.stemPairLine(4, 5), '天盤 戊（土） 與地盤 己（土） 比和');
    for (final p in const [1, 2, 3, 4, 6, 7, 8, 9]) {
      await tester.pumpWidget(_wrap(PalaceDetail(key: ValueKey(p), chart: chart, palace: p), Brightness.light));
      final pc = chart[p];
      expect(find.text(l.stemPairLine(pc.heavenStems.first, pc.earthStems.first)), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('小尺寸不溢位', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.of(Brightness.light),
      home: Center(child: SizedBox(width: 240, child: ChartBoard(chart: chart))),
    ));
    expect(tester.takeException(), isNull);
  });

  testWidgets('系統字級放大、標記多也不溢位重疊', (tester) async {
    // 找一個有宮帶 3 個以上標記的盤
    var c = chart;
    for (var h = 0; h < 24 * 60; h++) {
      final x = const ShiJiaEngine().compute(DateTime.utc(2026, 1, 1).add(Duration(hours: 2 * h)), settings: const TimeSettings());
      if (const [1, 2, 3, 4, 6, 7, 8, 9].any((p) => marksOf(x[p]).length >= 3)) {
        c = x;
        break;
      }
    }
    for (final w in const [240.0, 360.0]) {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.of(Brightness.light),
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Center(child: SizedBox(width: w, child: ChartBoard(chart: c))),
        ),
      ));
      expect(tester.takeException(), isNull);
    }
  });
}

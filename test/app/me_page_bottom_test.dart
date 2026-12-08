import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/app/main_shell.dart';
import 'package:qimen_compass/app/pages/me_page.dart';
import 'package:qimen_compass/app/services.dart';
import 'package:qimen_compass/app/settings/app_settings.dart';
import 'package:qimen_compass/app/theme/app_theme.dart';
import 'package:qimen_compass/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    for (final f in ['QmSans', 'QmSerif']) {
      final l = FontLoader(f);
      for (final w in ['Regular', 'Bold']) {
        l.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$f-$w.otf').readAsBytesSync())));
      }
      await l.load();
    }
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({'qm_guide_seen_welcome': true, 'qm_birth_date': '1979-09-01', 'qm_gender': 'male'});
    await AppSettings.instance.load();
  });

  for (final p in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('「我的」滑到底，最後一個 App 完整露出在底部導覽列上方（$p）', (tester) async {
      debugDefaultTargetPlatformOverride = p;
      tester.view.physicalSize = const Size(393 * 3, 852 * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
      tester.view.viewPadding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.of(Brightness.dark),
        locale: const Locale('zh'),
        supportedLocales: const [Locale('zh'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: AppServices(
          services: Services(),
          child: const MainShell(initial: MainTab.me),
        ),
      ));
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      for (var k = 0; k < 3; k++) {
        await tester.fling(find.descendant(of: find.byType(MePage), matching: find.byType(SingleChildScrollView)), const Offset(0, -400), 2500);
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 2));
        final pp = tester.state<ScrollableState>(find.descendant(of: find.byType(MePage), matching: find.byType(Scrollable)).first).position;
        debugPrint('ME_POS $k ${pp.pixels} max=${pp.maxScrollExtent} vp=${pp.viewportDimension}');
      }
      final last = find.byIcon(Icons.open_in_new).last;
      final navTop = tester.getTopLeft(find.byType(NavigationBar)).dy;
      final lastBottom = tester.getBottomLeft(find.ancestor(of: last, matching: find.byType(ListTile)).first).dy;
      final vp = tester.getRect(find.descendant(of: find.byType(MePage), matching: find.byType(SingleChildScrollView)));
      debugPrint('ME_BOTTOM $p navTop=$navTop lastBottom=$lastBottom viewport=$vp');
      expect(lastBottom, lessThanOrEqualTo(navTop));
      debugDefaultTargetPlatformOverride = null;
    });
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/app/pages/me_page.dart';
import 'package:qimen_compass/app/services.dart';
import 'package:qimen_compass/app/settings/app_settings.dart';
import 'package:qimen_compass/app/theme/app_theme.dart';
import 'package:qimen_compass/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.instance.load();
  });

  for (final p in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('「我的」滑到底後還能往回滑（$p）', (tester) async {
      debugDefaultTargetPlatformOverride = p;
      tester.view.physicalSize = const Size(390 * 3, 700 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.of(Brightness.dark),
        locale: const Locale('zh'),
        supportedLocales: const [Locale('zh'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: AppServices(services: Services(), child: const MePage()),
      ));
      await tester.pumpAndSettle();
      final pos = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      final bottom = pos.pixels;
      debugPrint('ME_SCROLL $p bottom=$bottom max=${pos.maxScrollExtent}');
      expect(bottom, greaterThan(0));
      await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 2000));
      await tester.pumpAndSettle();
      debugPrint('ME_SCROLL $p after=${pos.pixels}');
      expect(pos.pixels, 0);
      debugDefaultTargetPlatformOverride = null;
    });
  }
}

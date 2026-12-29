import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/app/main_shell.dart';
import 'package:qimen_compass/app/now_page.dart';
import 'package:qimen_compass/app/services.dart';
import 'package:qimen_compass/app/settings/app_settings.dart';
import 'package:qimen_compass/app/theme/app_theme.dart';
import 'package:qimen_compass/features/travel/travel_page.dart';
import 'package:qimen_compass/features/widget/home_widget_sync.dart';
import 'package:qimen_compass/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 點桌面小工具冷啟動到出行訣（1.11.5）：第一個畫面直接是出行訣，首頁之後才在底下補建。
void main() {
  testWidgets('小工具冷啟動：直接顯示出行訣，返回後是首頁', (tester) async {
    SharedPreferences.setMockInitialValues({
      'qm_guide_seen_welcome': true,
      'travel_intro_seen': true,
      'notify_permission_asked': true,
    });
    await AppSettings.instance.load();
    QimenHomeWidget.readyLaunchUri = Uri.parse('qimen://travel');
    addTearDown(() => QimenHomeWidget.readyLaunchUri = null);
    await tester.pumpWidget(AppServices(
      services: Services(),
      child: MaterialApp(
        theme: AppTheme.of(Brightness.dark),
        locale: const Locale('zh'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const MainShell(),
      ),
    ));
    await tester.pump();
    expect(find.byType(TravelPage), findsOneWidget);
    expect(find.byType(NowPage, skipOffstage: false), findsNothing);

    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(NowPage, skipOffstage: false), findsOneWidget);
    expect(find.byType(TravelPage), findsOneWidget);

    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(TravelPage), findsNothing);
    expect(find.byType(NowPage), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });
}

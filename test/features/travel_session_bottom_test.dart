import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/app/settings/app_settings.dart';
import 'package:qimen_compass/app/theme/app_theme.dart';
import 'package:qimen_compass/engine/engine.dart';
import 'package:qimen_compass/features/travel/travel_session_page.dart';
import 'package:qimen_compass/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 使用者回報（2026-12-28）：Android 三鍵導覽列蓋住出行訣計時頁的「開始」，滑到底也露不出來。
void main() {
  testWidgets('出行訣計時頁滑到底，「開始」完整露出在系統導覽列上方', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.instance.load();
    // 羅盤、感測器等外掛在測試環境沒有實作，一律回空值
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.allMessagesHandler = (channel, handler, message) async =>
        handler != null || channel.startsWith('flutter/')
            ? await handler?.call(message)
            : const StandardMethodCodec().encodeSuccessEnvelope(null);
    addTearDown(() => messenger.allMessagesHandler = null);

    const nav = 48.0;
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(360 * 3, 640 * 3);
    tester.view.padding = const FakeViewPadding(top: 24 * 3, bottom: nav * 3);
    tester.view.viewPadding = const FakeViewPadding(top: 24 * 3, bottom: nav * 3);
    addTearDown(tester.view.reset);

    final slot = const ChuXingPlanner().plan(DateTime(2026, 12, 28, 12), TravelEvent.general, count: 1).first;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.of(Brightness.dark),
      locale: const Locale('zh'),
      supportedLocales: const [Locale('zh'), Locale('en')],
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: TravelSessionPage(slot: slot, mode: SessionMode.walk, event: TravelEvent.general),
    ));
    await tester.pump(const Duration(seconds: 1));
    for (var i = 0; i < 3; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pump(const Duration(seconds: 1));
    }
    final start = find.byType(FilledButton).last;
    expect(tester.getBottomLeft(start).dy, lessThanOrEqualTo(640 - nav));
    await tester.pumpWidget(const SizedBox());
  });
}

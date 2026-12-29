import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/app/services.dart';
import 'package:qimen_compass/app/settings/app_settings.dart';
import 'package:qimen_compass/app/theme/app_theme.dart';
import 'package:qimen_compass/core/monetization/free_limits.dart';
import 'package:qimen_compass/core/monetization/usage_quota.dart';
import 'package:qimen_compass/engine/engine.dart';
import 'package:qimen_compass/features/travel/travel_log.dart';
import 'package:qimen_compass/features/travel/travel_session_page.dart';
import 'package:qimen_compass/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 出行訣：進頁不扣次數、按「開始」才扣；計時中返回要確認，離開後不留下計時。
void main() {
  testWidgets('按開始才扣次數；計時中返回先確認', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.instance.load();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.allMessagesHandler = (channel, handler, message) async =>
        handler != null || channel.startsWith('flutter/')
            ? await handler?.call(message)
            : const StandardMethodCodec().encodeSuccessEnvelope(null);
    addTearDown(() => messenger.allMessagesHandler = null);

    final quota = UsageQuota(limits: const FreeLimits(), storage: MemoryQuotaStorage());
    final slot = const ChuXingPlanner().plan(DateTime(2026, 12, 29, 12), TravelEvent.general, count: 1).first;
    await tester.pumpWidget(AppServices(
      services: Services(),
      child: MaterialApp(
        theme: AppTheme.of(Brightness.dark),
        locale: const Locale('zh'),
        supportedLocales: const [Locale('zh'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(
                builder: (_) => TravelSessionPage(slot: slot, mode: SessionMode.water, event: TravelEvent.general, quota: quota))),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    await tester.tap(find.text('go'));
    await settle();
    expect(await quota.check(), UsageAllowance.free); // 只進頁：沒扣
    await tester.scrollUntilVisible(find.text('開始'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('開始'));
    await settle();
    expect(await quota.check(), isNot(UsageAllowance.free));
    expect(TravelRunning.active, isTrue);

    await tester.binding.handlePopRoute();
    await settle();
    expect(find.text('要結束這次出行訣嗎？'), findsOneWidget);
    await tester.tap(find.text('留下'));
    await settle();
    expect(find.byType(TravelSessionPage), findsOneWidget);

    await tester.binding.handlePopRoute();
    await settle();
    await tester.tap(find.text('離開'));
    await settle();
    expect(find.byType(TravelSessionPage), findsNothing);
    expect(TravelRunning.active, isFalse);
    expect(await TravelLog.load(), isEmpty);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/app/services.dart';
import 'package:qimen_compass/l10n/l10n.dart';
import 'package:qimen_compass/shared/premium/onboard_trial.dart';
import 'package:qimen_compass/shared/premium/usage_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 新手試用提示：第一次結果頁「離開時」跳一次，不在結果頁或過場插頁上跳；之後不再跳。
void main() {
  const title = '免費試用 7 天';

  Future<void> pumpApp(WidgetTester tester, Services s, Future<void> Function(BuildContext c) onGo) async {
    await tester.pumpWidget(AppServices(
      services: s,
      child: MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: const [Locale('zh'), Locale('en')],
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        navigatorObservers: [OnboardTrial.observer],
        home: Builder(
          builder: (c) => Scaffold(body: Center(child: TextButton(onPressed: () => onGo(c), child: const Text('go')))),
        ),
      ),
    ));
  }

  Route<void> result() => MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('result')));

  Future<void> leaveResult(WidgetTester tester) async {
    Navigator.of(tester.element(find.text('result'))).pop();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    OnboardTrial.reset();
  });

  testWidgets('第一次 peek 結果：離開時跳一次，第二個功能不再跳', (tester) async {
    final s = Services();
    var feature = 'zeshi';
    await pumpApp(tester, s, (c) async {
      await peekPremium(c, feature: feature);
      if (c.mounted) await Navigator.of(c).push(result());
    });
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('result'), findsOneWidget);
    expect(find.text(title), findsNothing); // 結果頁上不跳

    await leaveResult(tester);
    expect(find.text(title), findsOneWidget);
    await tester.tap(find.text('之後再說'));
    await tester.pumpAndSettle();
    expect(find.text(title), findsNothing);
    expect((await SharedPreferences.getInstance()).getBool(OnboardTrial.kShown), isTrue);

    feature = 'house'; // 另一個功能第一次體驗：不再跳
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await leaveResult(tester);
    expect(find.text(title), findsNothing);
  });

  testWidgets('過場插頁（removeRoute）不算結果頁', (tester) async {
    final s = Services();
    await pumpApp(tester, s, (c) async {
      await OnboardTrial.arm(s, from: 'travel');
      final nav = Navigator.of(c);
      final pause = PageRouteBuilder<void>(pageBuilder: (_, __, ___) => const Scaffold(body: Text('pause')));
      nav.push(pause);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      nav.removeRoute(pause);
      nav.push(result());
    });
    await tester.tap(find.text('go'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('pause'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('result'), findsOneWidget);
    expect(find.text(title), findsNothing);
    await leaveResult(tester);
    expect(find.text(title), findsOneWidget);
  });

  testWidgets('天數提示已跳過：不跳', (tester) async {
    SharedPreferences.setMockInitialValues({'qm_trial_prompt_shown': ['3']});
    final s = Services();
    await pumpApp(tester, s, (c) async {
      await peekPremium(c, feature: 'zeshi');
      if (c.mounted) await Navigator.of(c).push(result());
    });
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await leaveResult(tester);
    expect(find.text(title), findsNothing);
  });
}

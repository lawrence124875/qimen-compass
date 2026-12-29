// 商店截圖（Play 上架用）：16 語＋荷瑞 × 8 張，輸出 1080×1920 PNG 到 test/store/goldens/<語言>/。
// 每張＝上方標題＋說明（store/screenshot_captions.json）＋下方縮小的 App 畫面（封閉測試回饋 2026-12：功能亮點＋情境＋文字）。
// 只在 workflow store_screenshots.yml 執行：flutter test test/store --update-goldens --dart-define=STORE_SHOTS=true
// 平常的 flutter test 會跳過。
import 'dart:io';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/app/home_page.dart';
import 'package:qimen_compass/app/now_page.dart';
import 'package:qimen_compass/compass/compass_page.dart';
import 'package:qimen_compass/engine/engine.dart' hide Element;
import 'package:qimen_compass/app/services.dart';
import 'package:qimen_compass/app/settings/app_settings.dart';
import 'package:qimen_compass/app/theme/app_theme.dart';
import 'package:qimen_compass/core/monetization/premium_service.dart';
import 'package:qimen_compass/features/course/course_page.dart';
import 'package:qimen_compass/features/almanac/almanac_page.dart';
import 'package:qimen_compass/features/personal/annual_report_page.dart';
import 'package:qimen_compass/features/travel/travel_page.dart';
import 'package:qimen_compass/features/zeshi/zeshi_page.dart';
import 'package:qimen_compass/l10n/l10n.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:qimen_compass/services/notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _enabled = bool.fromEnvironment('STORE_SHOTS');

Future<void> _loadFonts() async {
  final families = <String, List<String>>{
    'QmSans': ['assets/fonts/QmSans-Regular.otf', 'assets/fonts/QmSans-Bold.otf'],
    'QmSerif': ['assets/fonts/QmSerif-Regular.otf', 'assets/fonts/QmSerif-Bold.otf'],
    'QmFbSC': ['assets/fonts/QmFbSC-Regular.otf'],
    'QmFbJP': ['assets/fonts/QmFbJP-Regular.otf'],
    'QmFbKR': ['assets/fonts/QmFbKR-Regular.otf'],
    'QmFbTH': ['assets/fonts/QmFbTH-Regular.ttf'],
    'QmFbAR': ['assets/fonts/QmFbAR-Regular.ttf'],
  };
  for (final e in families.entries) {
    final loader = FontLoader(e.key);
    for (final f in e.value) {
      loader.addFont(rootBundle.load(f));
    }
    await loader.load();
  }
  // Material 圖示字型在 Flutter SDK 裡
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final loader = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await loader.load();
  }
}

/// 羅盤示意（測試環境沒有感測器）：固定朝向，標出開門。
Widget _compassShot() => Builder(builder: (context) {
      final t = DateTime.now();
      final chart = const ShiJiaEngine().compute(t,
          settings: AppSettings.instance.timeSettingsAt(t), method: AppSettings.instance.juMethod);
      return Scaffold(
        appBar: AppBar(title: Text(context.l10n.tabCompass)),
        body: Padding(
          padding: const EdgeInsets.fromLTRB(20, 40, 20, 0),
          child: Align(
            alignment: Alignment.topCenter,
            child: CompassDial(chart: chart, heading: 32, target: Door.kai, live: true),
          ),
        ),
      );
    });

final _screens = <String, Widget Function()>{
  '1_compass': _compassShot,
  '2_annual': () => const AnnualReportPage(year: 2027),
  '3_now': () => const NowPage(),
  '4_chart': () => const HomePage(),
  '5_travel': () => const TravelPage(),
  '6_zeshi': () => const ZeShiPage(),
  '7_almanac': () => const AlmanacPage(),
  '8_course': () => const CoursePage(),
};

/// 截圖外框：上方文字、下方圓角手機畫面（內部以 411×800 邏輯尺寸繪製再縮小）。
Widget _frame(BuildContext context, String title, String sub, Widget screen) {
  final t = Theme.of(context).textTheme;
  final cs = Theme.of(context).colorScheme;
  return Container(
    width: double.infinity,
    height: double.infinity,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color.lerp(cs.surface, cs.primary, 0.30)!, cs.surface],
      ),
    ),
    padding: const EdgeInsets.fromLTRB(28, 44, 28, 0),
    child: Column(children: [
      SizedBox(
        height: 132,
        child: Column(children: [
      Text(title,
          textAlign: TextAlign.center,
          maxLines: 2,
          style: serif(t.headlineMedium).copyWith(fontSize: 24, fontWeight: FontWeight.w700, color: cs.onSurface, height: 1.25)),
      const SizedBox(height: 12),
      Text(sub,
          textAlign: TextAlign.center,
          maxLines: 2,
          style: t.titleMedium?.copyWith(fontSize: 15, color: cs.onSurface.withValues(alpha: 0.78), height: 1.4)),
        ]),
      ),
      const SizedBox(height: 8),
      Expanded(
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: cs.primary.withValues(alpha: 0.55), width: 3),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 8))],
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(25)),
            child: FittedBox(
              fit: BoxFit.fitWidth,
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: 411,
                height: 800,
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(size: const Size(411, 800), padding: EdgeInsets.zero, viewPadding: EdgeInsets.zero),
                  child: screen,
                ),
              ),
            ),
          ),
        ),
      ),
    ]),
  );
}

void main() {
  if (!_enabled) {
    test('商店截圖（略過）', () {}, skip: '只在 store_screenshots.yml 執行');
    return;
  }

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      'qm_guide_seen_home': true,
      'qm_guide_seen_house': true,
      'qm_zeshi_intro_seen': true,
      'qm_div_guide_seen': true,
      'travel_intro_seen': true,
    });
    await AppSettings.instance.load();
    // 測試環境沒有通知外掛：先接上假的並完成初始化，否則出行訣頁會停在載入圈
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'), (c) async => c.method == 'initialize' ? true : null);
    await Notifications.init();
    await _loadFonts();
    debugDisableShadows = false;
  });

  final captions = jsonDecode(File('store/screenshot_captions.json').readAsStringSync()) as Map<String, dynamic>;
  // 只有商店資訊、App 沒有的語言（2026-12-21 荷、瑞）：英文 App 畫面配本語標題
  final en = AppLanguages.enabled.firstWhere((l) => l.code == 'en');
  final shotLangs = <(String, AppLanguage)>[for (final l in AppLanguages.enabled) (l.code, l), ('nl', en), ('sv', en)];
  for (final (code, lang) in shotLangs) {
    var n = 0;
    for (final s in _screens.entries) {
      final cap = (captions[code] as List)[n++] as List;
      testWidgets('$code ${s.key}', (tester) async {
        tester.view.physicalSize = const Size(1080, 1920);
        tester.view.devicePixelRatio = 2.625;
        addTearDown(tester.view.reset);
        L10n.language = lang;
        // 只有年度報告帶示範生日（不是任何人的資料），其他畫面維持未填
        final prefs = await SharedPreferences.getInstance();
        if (s.key == '2_annual') {
          await prefs.setString('qm_birth_date', '1982-02-17');
          await prefs.setInt('qm_birth_time', 540);
          await prefs.setString('qm_gender', 'f');
        } else {
          for (final k in ['qm_birth_date', 'qm_birth_time', 'qm_gender']) {
            await prefs.remove(k);
          }
        }
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.of(Brightness.dark),
          locale: lang.locale,
          supportedLocales: [for (final l in AppLanguages.all) l.locale],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: AppServices(
            services: Services(premium: FreePremium(premium: true)),
            child: Builder(builder: (context) => Scaffold(body: _frame(context, cap[0] as String, cap[1] as String, s.value()))),
          ),
        ));
        // 讓非同步載入（App 內容 JSON 等）完成
        for (var i = 0; i < 15; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
          await tester.pump(const Duration(milliseconds: 300));
        }
        // workflow 看到這行就不上傳
        if (find.byType(CircularProgressIndicator).evaluate().isNotEmpty) debugPrint('STILL_LOADING $code ${s.key}');
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$code/${s.key}.png'));
      });
    }
  }

  // 主題圖片 1024×500（每語一張）：圖示＋名稱＋簡短說明，文字取自 store/listing.json
  final listing = jsonDecode(File('store/listing.json').readAsStringSync()) as Map<String, dynamic>;
  final iconBytes = File('branding/play_icon_512.png').readAsBytesSync();
  for (final (code, lang) in shotLangs) {
    final storeOnly = code != lang.code;
    testWidgets('$code feature', (tester) async {
      tester.view.physicalSize = const Size(1024, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final l = listing[code] as Map<String, dynamic>;
      final theme = AppTheme.of(Brightness.dark);
      final icon = MemoryImage(iconBytes);
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        locale: lang.locale,
        supportedLocales: [for (final l in AppLanguages.all) l.locale],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: Builder(builder: (context) {
          final t = Theme.of(context).textTheme;
          final cs = Theme.of(context).colorScheme;
          return Scaffold(
            body: Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.55, 0),
                  radius: 1.2,
                  colors: [cs.primary.withValues(alpha: 0.28), cs.surface],
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 64),
              child: Row(children: [
                ClipRRect(borderRadius: BorderRadius.circular(56), child: Image(image: icon, width: 260, height: 260)),
                const SizedBox(width: 56),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(storeOnly ? (l['title'] as String).split(':').first : lookupAppLocalizations(lang.locale).appTitle,
                        style: serif(t.displaySmall)?.copyWith(fontWeight: FontWeight.w700, color: cs.onSurface)),
                    const SizedBox(height: 20),
                    Text(l['short'] as String,
                        style: t.titleLarge?.copyWith(color: cs.onSurface.withValues(alpha: 0.8), height: 1.4)),
                  ]),
                ),
              ]),
            ),
          );
        }),
      ));
      await tester.runAsync(() => precacheImage(icon, tester.element(find.byType(Scaffold))));
      await tester.pump();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$code/0_feature.png'));
    });
  }
}

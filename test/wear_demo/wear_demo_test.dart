// Wear OS 商店截圖用的手錶資料（.github/workflows/wear_screenshots.yml）。
// 只在 --dart-define=WEAR_DEMO=true 時產生：每個開放語言一份 build/wear_demo/<code>.json（與手機送到手錶的格式相同）。
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/app/settings/app_settings.dart';
import 'package:qimen_compass/features/wear/wear_sync.dart';
import 'package:qimen_compass/l10n/app_languages.dart';
import 'package:qimen_compass/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const enabled = bool.fromEnvironment('WEAR_DEMO');

  test('手錶示範資料', () async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.instance.load();
    final dir = Directory('build/wear_demo')..createSync(recursive: true);
    final now = DateTime.now();
    for (final lang in AppLanguages.enabled) {
      L10n.language = lang;
      final data = WearSync.build(lookupAppLocalizations(lang.locale), now, locked: false, hours: 24);
      File('${dir.path}/${lang.code}.json').writeAsStringSync(jsonEncode(data));
    }
  }, skip: !enabled);
}

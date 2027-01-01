import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/app/settings/app_settings.dart';
import 'package:qimen_compass/features/widget/home_widget_sync.dart';
import 'package:qimen_compass/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// widget_preview.yml 用：以現在時間產生小工具的真實資料，交給模擬器上的預覽畫面。平常測試略過。
void main() {
  const on = bool.fromEnvironment('WIDGET_DEMO');
  test('小工具預覽資料', skip: !on, () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({'qm_birth_date': '1988-02-04'});
    await AppSettings.instance.load();
    for (final lang in ['zh', 'de']) {
      L10n.language = AppLanguages.resolve([Locale(lang)]);
      final d = await QimenHomeWidget.build(lookupAppLocalizations(Locale(lang)), premium: true, now: DateTime.now());
      File('build/widget_demo/$lang.json')
        ..createSync(recursive: true)
        ..writeAsStringSync(jsonEncode(d));
    }
  });
}

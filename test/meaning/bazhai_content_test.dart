import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/engine/engine.dart';
import 'package:qimen_compass/l10n/l10n.dart';

/// 八宅說明（qimen-content app/bazhai）：每個開放語言都有八星 main/fit/avoid，段落與數量與 zh-Hant 一致。
void main() {
  final dir = Directory('assets/content/bazhai');
  final has = dir.existsSync() && File('${dir.path}/zh-Hant.json').existsSync();
  test('各語八宅說明齊全', () {
    Map<String, dynamic> read(String code) =>
        (jsonDecode(File('${dir.path}/$code.json').readAsStringSync()) as Map<String, dynamic>)['bazhai'] as Map<String, dynamic>;
    final base = read('zh-Hant');
    for (final lang in AppLanguages.enabled) {
      final f = File('${dir.path}/${lang.contentFolder}.json');
      expect(f.existsSync(), isTrue, reason: '缺 ${f.path}');
      final m = read(lang.contentFolder);
      for (final k in ['kua', 'group', 'vs', 'choose', 'home', 'faq']) {
        expect((m[k] as List).length, (base[k] as List).length, reason: '${lang.code} $k');
      }
      expect((m['badUse'] as String).isNotEmpty, isTrue);
      final stars = m['stars'] as Map<String, dynamic>;
      for (final s in BaZhaiStar.values) {
        for (final field in ['main', 'fit', 'avoid']) {
          expect(((stars[s.zh] as Map?)?[field] as String?)?.isNotEmpty, isTrue, reason: '${lang.code} ${s.zh}.$field');
        }
      }
    }
  }, skip: has ? false : '沒有 assets/content/bazhai（私人內容，只在 CI 檢查）');
}

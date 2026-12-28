import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

/// 無邊框畫面下，頁面沒包 SafeArea 時底部內容會被系統導覽列蓋住（2026-12-28 出行訣「開始」鍵）。
/// 每個 Scaffold 都要有 SafeArea；底部面板的內容也一樣。
void main() {
  // 不需要 SafeArea 的頁面：
  const allowed = {
    'lib/app/main_shell.dart', // NavigationBar 自己留高度
    'lib/features/travel/travel_log.dart', // ListView 未自訂 padding，會自動避開
  };

  test('每個 Scaffold 都避開系統導覽列', () {
    final missing = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final path = f.path.replaceAll(r'\', '/');
      if (!path.endsWith('.dart') || allowed.contains(path)) continue;
      final parts = f.readAsStringSync().split(RegExp(r'\bScaffold\('));
      for (var i = 1; i < parts.length; i++) {
        if (!parts[i].contains('SafeArea(')) missing.add('$path #$i');
      }
    }
    expect(missing, isEmpty);
  });
}

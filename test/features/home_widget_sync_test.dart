import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/app/settings/app_settings.dart';
import 'package:qimen_compass/app/services.dart';
import 'package:qimen_compass/app/theme/app_theme.dart';
import 'package:qimen_compass/features/widget/home_widget_sync.dart';
import 'package:qimen_compass/features/widget/widget_settings_page.dart';
import 'package:qimen_compass/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Map<String, String>> build({required bool premium, bool birth = true}) async {
    SharedPreferences.setMockInitialValues({if (birth) 'qm_birth_date': '1988-02-04'});
    await AppSettings.instance.load();
    return QimenHomeWidget.build(lookupAppLocalizations(const Locale('zh')), premium: premium, now: DateTime(2026, 11, 20, 10));
  }

  test('小工具資料：每個項目此刻都有一筆、九宮盤 84 個時辰', () async {
    final d = await build(premium: true);
    final items = jsonDecode(d['qm_w_items']!) as Map<String, dynamic>;
    final now = DateTime(2026, 11, 20, 10).millisecondsSinceEpoch;
    final later = DateTime(2026, 11, 26, 22).millisecondsSinceEpoch;
    for (final i in WidgetItem.values) {
      final list = (items[i.name] as List).cast<Map<String, dynamic>>();
      for (final t in [now, later]) {
        final hit = list.where((e) => t >= (e['s'] as int) && t < (e['e'] as int));
        expect(hit, isNotEmpty, reason: '${i.name} @ $t');
        expect((hit.first['m'] as String), isNotEmpty);
      }
    }
    final board = jsonDecode(d['qm_w_board']!) as List;
    expect(board, hasLength(84));
    expect(((board.first as Map)['c'] as List), hasLength(9));
    final names = jsonDecode(d['qm_w_names']!) as Map<String, dynamic>;
    expect(names['_hint1'], contains('3'));
  });

  test('已放的小工具：解析原生端資料，壞資料略過', () {
    final w = PlacedWidget.fromMap({'id': 5, 'size': 2, 'items': ['door', 'x', 'next'], 'board': true})!;
    expect((w.id, w.size, w.board), (5, WidgetSize.large, true));
    expect(w.items, [WidgetItem.door, WidgetItem.next]);
    expect(PlacedWidget.fromMap({'id': 5, 'size': 9}), isNull);
  });

  test('大尺寸九宮盤開關：沒存過照舊顯示、可存可讀', () {
    expect(QimenHomeWidget.decodeDefaults(null).board, isTrue);
    final old = QimenHomeWidget.decodeDefaults('{"2":"door,next"}');
    expect(old.board, isTrue);
    expect(old.items[WidgetSize.large], [WidgetItem.door, WidgetItem.next]);
    final six = WidgetItem.values.take(6).toList();
    final raw = QimenHomeWidget.encodeDefaults({...old.items, WidgetSize.large: six}, board: false);
    expect((jsonDecode(raw) as Map).values, everyElement(isA<String>()));
    final back = QimenHomeWidget.decodeDefaults(raw);
    expect(back.board, isFalse);
    expect(back.items[WidgetSize.large], six);
    expect(WidgetSize.large.maxItems(board: true), 2);
    expect(WidgetSize.large.maxItems(board: false), 6);
    expect(WidgetSize.medium.maxItems(board: false), 3);
  });

  testWidgets('設定頁：關掉九宮盤可選 6 項，開回來只留 2 項', (t) async {
    t.view.physicalSize = const Size(1200, 9000);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    await AppSettings.instance.load();
    final saved = <String, Object?>{};
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('home_widget'), (c) async {
      if (c.method == 'saveWidgetData') saved[(c.arguments as Map)['id'] as String] = (c.arguments as Map)['data'];
      if (c.method == 'getWidgetData') return saved[(c.arguments as Map)['id']];
      return c.method == 'isRequestPinWidgetSupported' ? false : true;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('home_widget'), null));
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.of(Brightness.dark),
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: AppServices(services: Services(), child: const WidgetSettingsPage()),
    ));
    await t.pumpAndSettle();
    final sw = find.byType(SwitchListTile);
    await t.tap(sw);
    await t.pumpAndSettle();
    // 大尺寸是最後一張卡片：再勾 5 項，第 7 項會頂掉第 1 項
    final boxes = find.descendant(of: find.byType(Card).last, matching: find.byType(CheckboxListTile));
    for (var i = 2; i < 7; i++) {
      await t.tap(boxes.at(i));
      await t.pumpAndSettle();
    }
    var d = QimenHomeWidget.decodeDefaults(saved['qm_w_def'] as String?);
    expect(d.board, isFalse);
    expect(d.items[WidgetSize.large], WidgetItem.values.sublist(1, 7));
    await t.tap(sw);
    await t.pumpAndSettle();
    d = QimenHomeWidget.decodeDefaults(saved['qm_w_def'] as String?);
    expect(d.board, isTrue);
    expect(d.items[WidgetSize.large], WidgetItem.values.sublist(1, 3));
  });

  test('免費版：訂閱項目上鎖、沒有九宮盤', () async {
    final d = await build(premium: false);
    final items = jsonDecode(d['qm_w_items']!) as Map<String, dynamic>;
    final p = (items['pdir'] as List).single as Map;
    expect(p['u'], QimenHomeWidget.uriPaywall);
    expect(jsonDecode(d['qm_w_board']!), isEmpty);
  });

  test('沒填生日：個人項目提示設定生日', () async {
    final d = await build(premium: true, birth: false);
    final items = jsonDecode(d['qm_w_items']!) as Map<String, dynamic>;
    expect(((items['pcolor'] as List).single as Map)['u'], QimenHomeWidget.uriMe);
  });
}

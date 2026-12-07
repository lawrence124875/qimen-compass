import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 重現：IndexedStack 裡多個分頁的 ListView 共用同一個 PrimaryScrollController。
Widget _tab(String name, int n) => Scaffold(
      appBar: AppBar(title: Text(name)),
      body: ListView(children: [for (var i = 0; i < n; i++) SizedBox(height: 60, child: Text('$name $i'))]),
    );

void main() {
  for (final p in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('分頁共用 PrimaryScrollController 時，第二分頁可來回捲動（$p）', (tester) async {
      debugDefaultTargetPlatformOverride = p;
      final index = ValueNotifier(0);
      await tester.pumpWidget(MaterialApp(
        home: ValueListenableBuilder<int>(
          valueListenable: index,
          builder: (_, i, __) => IndexedStack(index: i, children: [_tab('now', 30), _tab('me', 14)]),
        ),
      ));
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      index.value = 1;
      await tester.pumpAndSettle();
      final list = find.byType(ListView); // 只會找到畫面上的「me」
      final pos = tester.state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable))).position;
      for (var k = 0; k < 3; k++) {
        await tester.drag(list, const Offset(0, -2000));
        await tester.pumpAndSettle();
        final b = pos.pixels;
        await tester.drag(list, const Offset(0, 2000));
        await tester.pumpAndSettle();
        debugPrint('TAB_SCROLL $p bottom=$b after=${pos.pixels} max=${pos.maxScrollExtent}');
        expect(b, greaterThan(0));
        expect(pos.pixels, 0);
      }
      debugDefaultTargetPlatformOverride = null;
    });
  }
}

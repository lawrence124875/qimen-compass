import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:qimen_compass/app/services.dart';
import 'package:qimen_compass/app/settings/app_settings.dart';
import 'package:qimen_compass/app/theme/app_theme.dart';
import 'package:qimen_compass/features/widget/home_widget_sync.dart';
import 'package:qimen_compass/features/widget/widget_settings_page.dart';
import 'package:qimen_compass/l10n/l10n.dart';

/// 只給 widget_preview.yml 用的進入點：跑真的同步與「全部小工具改用這裡的設定」，第 1 次走更新廣播、第 2 次走直接重畫。
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final out = ValueNotifier('…');
  runApp(MaterialApp(
    home: Scaffold(body: Center(child: ValueListenableBuilder(valueListenable: out, builder: (_, v, __) => Text(v)))),
  ));
  try {
    await AppSettings.instance.load();
    L10n.language = AppLanguages.resolve(const [Locale('zh')]);
    await QimenHomeWidget.sync(L10n.current, premium: true);
    final d = await QimenHomeWidget.defaults();
    final first = d.board;
    final items = WidgetItem.values.take(first ? 3 : 6).toList();
    final next = {...d.items, WidgetSize.large: items};
    if (first) {
      await HomeWidget.saveWidgetData<String>('qm_w_def', QimenHomeWidget.encodeDefaults(next, board: false));
      await HomeWidget.saveWidgetData<String>('qm_w_cfg', '{}');
      await HomeWidget.updateWidget(qualifiedAndroidName: WidgetSize.large.androidName);
    } else {
      await QimenHomeWidget.saveDefaults(next, board: false, resetCustom: true);
      // 接著顯示真的設定頁，截圖看「已放在桌面的小工具」
      return runApp(MaterialApp(
        theme: AppTheme.of(Brightness.dark),
        locale: const Locale('zh'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AppServices(services: Services(), child: const WidgetSettingsPage()),
      ));
    }
    final placed = await QimenHomeWidget.placed();
    out.value = 'first=$first\n${placed?.map((w) => '${w.id} ${w.size.name} ${w.board} ${w.items.map((e) => e.name).join(',')}').join('\n')}';
  } catch (e, s) {
    out.value = '$e\n$s';
  }
}

import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';

import '../../app/services.dart';
import '../../app/theme/app_theme.dart';
import '../../l10n/l10n.dart';
import 'home_widget_sync.dart';

/// 「我的 → 桌面小工具」：設定小、中、大三種尺寸的預設顯示項目（依勾選順序），可一鍵套用到已放的小工具、加到桌面。
/// 已放的小工具列在最下面，點了開原生 QimenWidgetConfigActivity 個別修改（Android 12 以上也可在桌面長按）。
class WidgetSettingsPage extends StatefulWidget {
  const WidgetSettingsPage({super.key});

  @override
  State<WidgetSettingsPage> createState() => _WidgetSettingsPageState();
}

class _WidgetSettingsPageState extends State<WidgetSettingsPage> with WidgetsBindingObserver {
  Map<WidgetSize, List<WidgetItem>>? _d;
  bool _board = true;
  bool _canPin = false;
  List<PlacedWidget>? _placed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadPlaced();
    QimenHomeWidget.defaults().then((d) {
      if (mounted) {
        setState(() {
          _d = {for (final e in d.items.entries) e.key: [...e.value]};
          _board = d.board;
        });
      }
    });
    HomeWidget.isRequestPinWidgetSupported().then((v) {
      if (mounted) setState(() => _canPin = v ?? false);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 從桌面或原生設定畫面回來時重讀。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadPlaced();
  }

  Future<void> _loadPlaced() async {
    final p = await QimenHomeWidget.placed();
    if (mounted) setState(() => _placed = p);
  }

  Future<void> _save({bool resetCustom = false}) async {
    await QimenHomeWidget.saveDefaults(_d!, board: _board, resetCustom: resetCustom);
    await _loadPlaced();
  }

  void _toggle(WidgetSize s, WidgetItem i, bool on) {
    final list = _d![s]!;
    setState(() {
      if (on) {
        if (list.length >= s.maxItems(board: _board)) list.removeAt(0);
        list.add(i);
      } else {
        list.remove(i);
      }
    });
    _save();
  }

  /// 大尺寸顯示／不顯示九宮盤；改回顯示時只留前 2 項。
  void _toggleBoard(bool on) {
    final list = _d![WidgetSize.large]!;
    setState(() {
      _board = on;
      final max = WidgetSize.large.maxItems(board: on);
      if (list.length > max) list.removeRange(max, list.length);
    });
    _save();
  }

  String _sizeTitle(AppLocalizations l, WidgetSize s) => switch (s) {
        WidgetSize.small => l.widgetSizeSmall,
        WidgetSize.medium => l.widgetSizeMedium,
        WidgetSize.large => l.widgetSizeLarge,
      };

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final qm = context.qm;
    final text = Theme.of(context).textTheme;
    final premium = AppServices.of(context).isPremium;
    final d = _d;
    return Scaffold(
      appBar: AppBar(title: Text(l.widgetSettingsTitle)),
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(top: false, child: ListView(padding: const EdgeInsets.fromLTRB(12, 4, 12, 24), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
                child: Text(l.widgetSettingsHint, style: text.bodyMedium?.copyWith(color: qm.textMuted)),
              ),
              for (final s in WidgetSize.values)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      ListTile(
                        title: Text(_sizeTitle(l, s), style: text.titleMedium),
                        subtitle: Text(l.widgetPickHint(s.maxItems(board: _board))),
                        trailing: _canPin
                            ? TextButton.icon(
                                icon: const Icon(Icons.add_to_home_screen, size: 18),
                                label: Text(l.widgetPin),
                                onPressed: () => HomeWidget.requestPinWidget(qualifiedAndroidName: s.androidName),
                              )
                            : null,
                      ),
                      if (s == WidgetSize.large)
                        SwitchListTile(
                          dense: true,
                          value: _board,
                          onChanged: _toggleBoard,
                          secondary: Icon(premium ? Icons.grid_view_rounded : Icons.lock_outline, color: qm.primary),
                          title: Text(l.widgetBoard),
                          subtitle: Text(l.widgetBoardHint(WidgetSize.large.max, WidgetSize.largeMaxNoBoard)),
                        ),
                      for (final i in WidgetItem.values)
                        CheckboxListTile(
                          dense: true,
                          value: d[s]!.contains(i),
                          onChanged: (v) => _toggle(s, i, v ?? false),
                          title: Text(d[s]!.contains(i) ? '${d[s]!.indexOf(i) + 1}. ${widgetItemName(l, i)}' : widgetItemName(l, i)),
                          secondary: i.premium && !premium ? Icon(Icons.lock_outline, size: 18, color: qm.textMuted) : null,
                        ),
                    ]),
                  ),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.sync),
                label: Text(l.widgetApplyAll),
                onPressed: () async {
                  await _save(resetCustom: true);
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_placed?.isEmpty ?? false ? l.widgetPlacedNone : l.widgetApplied)));
                },
              ),
              if (_placed case final placed?)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(children: [
                        ListTile(
                          title: Text(l.widgetPlacedTitle, style: text.titleMedium),
                          subtitle: Text(placed.isEmpty ? l.widgetPlacedNone : l.widgetPlacedHint),
                        ),
                        for (final w in placed)
                          ListTile(
                            dense: true,
                            title: Text(_sizeTitle(l, w.size)),
                            subtitle: Text([
                              if (w.board) l.tabChart,
                              for (final i in w.items) widgetItemName(l, i),
                            ].join(l.separator)),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => QimenHomeWidget.configure(w.id),
                          ),
                      ]),
                    ),
                  ),
                ),
            ])),
    );
  }
}

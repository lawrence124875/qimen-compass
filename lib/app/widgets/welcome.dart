import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../main_shell.dart';
import '../services.dart';
import '../settings/app_settings.dart';
import '../theme/app_theme.dart';

/// 新手導覽（封閉測試回饋，2026-12）：第一次開 App 全螢幕 4 頁，可略過；每頁「試試看」直接切到該分頁。
/// 設定頁「新手導覽」可重看。看過記在 qm_guide_seen_welcome。
class WelcomeTour {
  WelcomeTour._();

  static const id = 'welcome';

  static Future<void> maybeShow(BuildContext context) async {
    if (AppSettings.instance.guideSeen(id)) return;
    await show(context);
  }

  static Future<void> show(BuildContext context) async {
    AppSettings.instance.markGuideSeen(id);
    final target = await Navigator.of(context).push<MainTab>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => const _WelcomePage()),
    );
    if (target != null) {
      if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      MainShell.select(target);
    }
  }
}

class _Step {
  const _Step(this.icon, this.title, this.body, this.tab);
  final IconData icon;
  final String title, body;
  final MainTab tab;
}

class _WelcomePage extends StatefulWidget {
  const _WelcomePage();

  @override
  State<_WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<_WelcomePage> {
  final _ctrl = PageController();
  int _i = 0;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final qm = context.qm;
    final text = Theme.of(context).textTheme;
    final steps = [
      if (AppServices.of(context).featureEnabled('compass'))
        _Step(Icons.explore, l.welcome1Title, l.welcome1Body, MainTab.compass),
      _Step(Icons.wb_sunny, l.welcome2Title, l.welcome2Body, MainTab.now),
      _Step(Icons.grid_view_rounded, l.welcome3Title, l.welcome3Body, MainTab.chart),
      _Step(Icons.home_outlined, l.welcome4Title, l.welcome4Body, MainTab.me),
    ];
    final last = _i == steps.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
          child: Column(children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l.guideSkip)),
            ),
            Expanded(
              child: PageView(
                controller: _ctrl,
                onPageChanged: (i) => setState(() => _i = i),
                children: [
                  for (final s in steps)
                    Center(
                      child: SingleChildScrollView(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                            width: 128,
                            height: 128,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: qm.primary.withValues(alpha: 0.14)),
                            child: Icon(s.icon, size: 64, color: qm.primary),
                          ),
                          const SizedBox(height: 28),
                          Text(s.title, textAlign: TextAlign.center, style: serif(text.headlineSmall).copyWith(color: qm.text)),
                          const SizedBox(height: 16),
                          Text(s.body,
                              textAlign: TextAlign.center, style: text.bodyLarge?.copyWith(color: qm.textMuted, height: 1.6)),
                          const SizedBox(height: 24),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.touch_app_outlined),
                            label: Text(l.welcomeTry),
                            onPressed: () => Navigator.of(context).pop(s.tab),
                          ),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var k = 0; k < steps.length; k++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: k == _i ? 20 : 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), color: k == _i ? qm.primary : qm.border),
                ),
            ]),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: last
                    ? () => Navigator.of(context).pop()
                    : () => _ctrl.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
                child: Text(last ? l.guideStart : l.guideNext),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

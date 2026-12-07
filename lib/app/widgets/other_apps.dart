import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/l10n.dart';
import '../links.dart';
import '../theme/app_theme.dart';

/// 「LC Lab 其他 App」區塊（2026-12 使用者要求：放在「我的」最下方，不放設定裡）。
class OtherAppsSection extends StatelessWidget {
  const OtherAppsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 6),
        child: Text(l.otherAppsTitle, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: context.qm.textMuted)),
      ),
      Card(
        child: Column(children: [
          _OtherAppTile(app: otherAppQiangua, name: l.otherAppQianguaName, desc: l.otherAppQianguaDesc),
          _OtherAppTile(app: otherAppTarot, name: l.otherAppTarotName, desc: l.otherAppTarotDesc),
          _OtherAppTile(app: otherAppEnglish, name: l.otherAppEnglishName, desc: l.otherAppEnglishDesc),
        ]),
      ),
    ]);
  }
}

class _OtherAppTile extends StatelessWidget {
  const _OtherAppTile({required this.app, required this.name, required this.desc, this.fallback = Icons.apps});

  final OtherApp app;
  final IconData fallback;
  final String name;
  final String desc;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.asset(app.icon,
              width: 44, height: 44, errorBuilder: (context, _, __) => Container(
                    width: 44, height: 44, color: context.qm.primary.withValues(alpha: 0.18), child: Icon(fallback, color: context.qm.primary))),
        ),
        title: Text(name),
        subtitle: Text(desc),
        trailing: const Icon(Icons.open_in_new, size: 18),
        onTap: () => launchUrl(Uri.parse(app.url), mode: LaunchMode.externalApplication),
      );
}

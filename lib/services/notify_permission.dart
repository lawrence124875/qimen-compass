import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart' show openAppSettings;

import '../app/app_refresh.dart';
import '../l10n/l10n.dart';
import 'notifications.dart';

/// 通知還沒允許就請求；仍不允許時提示並提供「開啟設定」。回傳是否允許。
Future<bool> ensureNotifyPermission(BuildContext context) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l = context.l10n;
  var ok = false;
  try {
    ok = await Notifications.enabled() || await Notifications.requestPermission();
  } catch (_) {}
  if (ok) return true;
  messenger?.showSnackBar(SnackBar(
    content: Text(l.travelNotifyDenied),
    persist: false, // 有按鈕的 SnackBar 預設不會自動消失
    duration: const Duration(seconds: 6),
    action: SnackBarAction(label: l.travelOpenSettings, onPressed: () => openAppSettings()),
  ));
  return false;
}

/// 系統沒允許通知時顯示一列「通知未開啟」＋開啟設定；允許後（回到 App）自動消失。
class NotifyDeniedTile extends StatefulWidget {
  const NotifyDeniedTile({super.key});

  @override
  State<NotifyDeniedTile> createState() => _NotifyDeniedTileState();
}

class _NotifyDeniedTileState extends State<NotifyDeniedTile> {
  bool _denied = false;

  @override
  void initState() {
    super.initState();
    AppRefresh.resumed.addListener(_check);
    _check();
  }

  Future<void> _check() async {
    try {
      final denied = !await Notifications.enabled();
      if (mounted && denied != _denied) setState(() => _denied = denied);
    } catch (_) {}
  }

  @override
  void dispose() {
    AppRefresh.resumed.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_denied) return const SizedBox.shrink();
    final l = context.l10n;
    final cs = Theme.of(context).colorScheme;
    return Card(
      color: cs.errorContainer,
      child: ListTile(
        leading: Icon(Icons.notifications_off_outlined, color: cs.onErrorContainer),
        title: Text(l.travelNotifyDenied, style: TextStyle(color: cs.onErrorContainer)),
        trailing: TextButton(
          onPressed: () async {
            // 第一次先跳系統詢問；已拒絕過才開系統設定
            if (!await Notifications.requestPermission()) await openAppSettings();
            await _check();
          },
          child: Text(l.travelOpenSettings),
        ),
      ),
    );
  }
}

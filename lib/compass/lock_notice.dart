import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services/notifications.dart';

/// 離開過 App：室內鎖定／對牆的方向已不準，提示重新鎖定。
void showLockLost() {
  final context = Notifications.navigatorKey.currentContext;
  if (context == null) return;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(L10n.current.compassLockLost), duration: const Duration(seconds: 6)));
}

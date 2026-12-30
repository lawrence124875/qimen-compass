import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// 本機記住的統計設定。
/// [choice]：使用者自己選過的開關；null＝沒選過，照地區預設。
/// [consentRequired]：上次查到的地區是否要先同意（歐洲經濟區、英國、瑞士）；null＝還沒查到。
typedef UsageSharingState = ({bool? choice, bool? consentRequired});

/// 「分享匿名使用統計與當機報告」開關（REFERENCE §18.4）。關著時 Analytics 與 Crashlytics 都不蒐集。
///
/// - 歐洲經濟區、英國、瑞士：預設關，使用者自己打開才開始。
/// - 其他地區：預設開，可隨時關掉。
/// - 地區還沒查到：先關著，查到後再照上面決定。使用者選過的一律照他的。
///
/// 實際開關 Firebase 由 [apply] 處理（main.dart 傳入），查地區由 AdMobAds.consentRequired，本類別都不碰。
class UsageSharing {
  UsageSharing({required UsageSharingState initial, required UsageSharingStore store, this.apply})
      : _state = initial,
        _store = store,
        enabled = ValueNotifier(decide(initial) ?? false);

  final ValueNotifier<bool> enabled;
  final UsageSharingStore _store;
  final Future<void> Function(bool enabled)? apply;
  UsageSharingState _state;

  /// 要不要蒐集；null＝地區未知，還不能決定。
  static bool? decide(UsageSharingState s) =>
      s.choice ?? (s.consentRequired == null ? null : !s.consentRequired!);

  /// 已經能決定開或關（選過，或知道地區）。
  bool get decided => decide(_state) != null;

  Future<void> set(bool value) async {
    if (enabled.value == value) return;
    await _update((choice: value, consentRequired: _state.consentRequired));
  }

  /// 查到地區後呼叫；[consentRequired] 為 null（例如離線）時維持現狀。
  Future<void> regionChecked(bool? consentRequired) async {
    if (consentRequired == null || consentRequired == _state.consentRequired) return;
    await _update((choice: _state.choice, consentRequired: consentRequired));
  }

  Future<void> _update(UsageSharingState next) async {
    final before = decide(_state);
    _state = next;
    final on = decide(next)!;
    enabled.value = on;
    await _store.save(next);
    if (before != on) await apply?.call(on);
  }
}

abstract class UsageSharingStore {
  Future<UsageSharingState> load();
  Future<void> save(UsageSharingState state);
}

class MemoryUsageSharingStore implements UsageSharingStore {
  MemoryUsageSharingStore([this.value = (choice: null, consentRequired: null)]);

  UsageSharingState value;

  @override
  Future<UsageSharingState> load() async => value;

  @override
  Future<void> save(UsageSharingState state) async => value = state;
}

/// 存在 App 文件資料夾的 `usage_sharing.json`。
class FileUsageSharingStore implements UsageSharingStore {
  Future<File> _file() async => File('${(await getApplicationDocumentsDirectory()).path}/usage_sharing.json');

  /// 1.13.0 以前只有 `enabled`，而且只在使用者切換時才寫檔，所以有值就是他自己選的。
  static UsageSharingState decode(String text) {
    final m = jsonDecode(text) as Map;
    return (choice: m['enabled'] as bool?, consentRequired: m['consentRequired'] as bool?);
  }

  static String encode(UsageSharingState s) =>
      jsonEncode({'enabled': s.choice, 'consentRequired': s.consentRequired});

  @override
  Future<UsageSharingState> load() async {
    try {
      final f = await _file();
      if (await f.exists()) return decode(await f.readAsString());
    } catch (_) {
      // 讀不到：當作沒選過，查到地區前不蒐集
    }
    return (choice: null, consentRequired: null);
  }

  @override
  Future<void> save(UsageSharingState state) async {
    try {
      await (await _file()).writeAsString(encode(state));
    } catch (_) {
      // 寫不進去：本次仍生效，下次啟動重新查地區
    }
  }
}

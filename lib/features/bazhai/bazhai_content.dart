import 'dart:convert';

import 'package:flutter/services.dart';

import '../../l10n/l10n.dart';

/// 八宅說明與建議（HANDOFF §15）。內容在 qimen-content `app/bazhai/<語言>.json`，CI 複製到 `assets/content/bazhai/`。
/// 缺語言退回 en；讀不到時回傳 null（畫面只顯示 App 內的簡短文字）。
class BaZhaiContent {
  BaZhaiContent._(this._m);

  final Map<String, dynamic> _m;

  static const _dir = 'assets/content/bazhai';
  static BaZhaiContent? _cache;
  static String? _cacheLang;

  static Future<BaZhaiContent?> load(AppLanguage lang, {AssetBundle? bundle}) async {
    if (_cache != null && _cacheLang == lang.code) return _cache;
    final b = bundle ?? rootBundle;
    for (final code in [lang.contentFolder, lang.code, 'en']) {
      try {
        final j = jsonDecode(await b.loadString('$_dir/$code.json')) as Map<String, dynamic>;
        _cacheLang = lang.code;
        return _cache = BaZhaiContent._(j['bazhai'] as Map<String, dynamic>);
      } catch (_) {}
    }
    return null;
  }

  List<String> _list(String k) => [for (final s in (_m[k] as List? ?? const [])) '$s'];

  List<(String, String)> _pairs(String k, String a, String b) => [
        for (final e in (_m[k] as List? ?? const []))
          if (e is Map) ('${e[a] ?? ''}', '${e[b] ?? ''}'),
      ];

  /// 命卦是什麼。
  List<String> get kua => _list('kua');

  /// 東四命／西四命。
  List<String> get group => _list('group');

  /// 八宅與奇門宅盤。
  List<String> get vs => _list('vs');

  String get badUse => '${_m['badUse'] ?? ''}';

  /// 選房子（標題、內文）。
  List<(String, String)> get choose => _pairs('choose', 'h', 'p');

  /// 現有房子。
  List<(String, String)> get home => _pairs('home', 'h', 'p');

  List<(String, String)> get faq => _pairs('faq', 'q', 'a');

  /// 星：main（星名五行、主什麼）、fit（適合）、avoid（不適合）；[zh] 為繁中星名。
  String? star(String zh, String field) => ((_m['stars'] as Map?)?[zh] as Map?)?[field] as String?;
}

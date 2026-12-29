import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../engine/engine.dart' hide Element;
import 'cities.dart';

/// App 設定：外觀、排盤（定元方法、子時換日、真太陽時城市）、首次引導。
/// 啟動時 [load]，畫面用 ListenableBuilder 監聽；排盤一律經 [timeSettingsAt]／[juMethod]。
class AppSettings extends ChangeNotifier {
  AppSettings._();

  static final instance = AppSettings._();

  static const _kThemeMode = 'qm_theme_mode';
  static const _kJuMethod = 'qm_ju_method';
  static const _kZiHour = 'qm_zi_hour';
  static const _kDst = 'qm_dst_deduct'; // 1＝扣除夏令時間（預設）；0＝照手機鐘面
  static const _kSolarCity = 'qm_solar_city'; // -1＝不用真太陽時；-2＝目前位置（GPS）；≥0＝kCities 索引
  static const _kSolarLon = 'qm_solar_lon'; // GPS 取得的經度
  static const solarGps = -2;
  static const _kGuidePrefix = 'qm_guide_seen_';

  SharedPreferences? _prefs;
  ThemeMode _themeMode = ThemeMode.system;
  JuMethod _juMethod = JuMethod.chaiBu;
  ZiHourMode _ziHour = ZiHourMode.nextDay;
  bool _dstDeduct = true;
  int _solarCity = -1;
  double? _gpsLon;

  ThemeMode get themeMode => _themeMode;
  JuMethod get juMethod => _juMethod;
  ZiHourMode get ziHour => _ziHour;

  /// 排盤是否扣除夏令時間（真太陽時依經度計算，不受影響）。
  bool get dstDeduct => _dstDeduct;

  /// 裝置時區的時差與夏令時間判斷；測試可換成固定規則。
  static ZoneClock zone = ZoneClock((t) => t.toLocal().timeZoneOffset);

  /// 排盤相關設定的摘要：改了才需要重算推播、小工具與各卡片（外觀等設定不算）。
  String get chartKey =>
      '${_juMethod.index}/${_ziHour.index}/$_dstDeduct/${solarLongitude?.toStringAsFixed(1)}';

  /// 真太陽時所用城市；null＝不用真太陽時或用目前位置。
  City? get solarCity => _solarCity >= 0 && _solarCity < kCities.length ? kCities[_solarCity] : null;
  int get solarCityIndex => _solarCity;

  /// 用目前位置（GPS）時的經度。
  double? get gpsLongitude => _gpsLon;

  /// 真太陽時所用經度；null＝不用真太陽時。
  double? get solarLongitude => _solarCity == solarGps ? _gpsLon : solarCity?.longitude;

  Future<void> load() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      T pick<T>(List<T> values, String key, T fallback) {
        final i = p.getInt(key);
        return i != null && i >= 0 && i < values.length ? values[i] : fallback;
      }

      _themeMode = pick(ThemeMode.values, _kThemeMode, ThemeMode.system);
      _juMethod = pick(JuMethod.values, _kJuMethod, JuMethod.chaiBu);
      _ziHour = pick(ZiHourMode.values, _kZiHour, ZiHourMode.nextDay);
      _dstDeduct = p.getInt(_kDst) != 0;
      _solarCity = p.getInt(_kSolarCity) ?? -1;
      _gpsLon = p.getDouble(_kSolarLon);
    } catch (_) {
      // 讀不到設定時用預設值。
    }
  }

  /// [instant] 當下的排盤時間設定（時區取裝置；預設扣除夏令時間）。
  TimeSettings timeSettingsAt(DateTime instant) {
    final lon = solarLongitude;
    final offsetAt = _dstDeduct ? zone.standard : zone.wall;
    return TimeSettings(
      utcOffset: offsetAt(instant),
      offsetAt: offsetAt,
      wallOffsetAt: zone.wall,
      trueSolarTime: lon != null,
      longitude: lon,
      ziHour: _ziHour,
    );
  }

  /// [instant] 排盤時是否扣了夏令時間（畫面顯示一行說明用）。
  bool dstDeductedAt(DateTime instant) => _dstDeduct && solarLongitude == null && zone.isDst(instant);

  /// 存進紀錄的排盤依據：之後改設定，舊紀錄仍用當時的算法重看。
  Map<String, Object?> basisAt(DateTime instant) => {
        'ju': _juMethod.name,
        'zi': _ziHour.name,
        'off': timeSettingsAt(instant).utcOffset.inMinutes,
        if (solarLongitude != null) 'lon': solarLongitude,
      };

  /// 由紀錄的排盤依據還原設定；1.12.0 之前的紀錄沒有存，照當時的做法（手機鐘面、不扣夏令時間）。
  (TimeSettings, JuMethod) fromBasis(Object? basis, DateTime instant) {
    if (basis is! Map) {
      final off = zone.wall(instant);
      return (
        TimeSettings(utcOffset: off, trueSolarTime: solarLongitude != null, longitude: solarLongitude, ziHour: _ziHour),
        _juMethod,
      );
    }
    final lon = basis['lon'], off = basis['off'];
    return (
      TimeSettings(
        utcOffset: off is int ? Duration(minutes: off) : zone.wall(instant),
        trueSolarTime: lon is num,
        longitude: lon is num ? lon.toDouble() : null,
        ziHour: ZiHourMode.values.asNameMap()[basis['zi']] ?? _ziHour,
      ),
      JuMethod.values.asNameMap()[basis['ju']] ?? _juMethod,
    );
  }

  /// 首次引導是否已看過（[id] 例如 home）。
  bool guideSeen(String id) => _prefs?.getBool('$_kGuidePrefix$id') ?? false;
  void markGuideSeen(String id) => _prefs?.setBool('$_kGuidePrefix$id', true);

  void _save(String key, int v) {
    notifyListeners();
    _prefs?.setInt(key, v);
  }

  set themeMode(ThemeMode m) {
    if (m == _themeMode) return;
    _themeMode = m;
    _save(_kThemeMode, m.index);
  }

  set juMethod(JuMethod m) {
    if (m == _juMethod) return;
    _juMethod = m;
    _save(_kJuMethod, m.index);
  }

  set ziHour(ZiHourMode m) {
    if (m == _ziHour) return;
    _ziHour = m;
    _save(_kZiHour, m.index);
  }

  set dstDeduct(bool on) {
    if (on == _dstDeduct) return;
    _dstDeduct = on;
    _save(_kDst, on ? 1 : 0);
  }

  set solarCityIndex(int i) {
    if (i == _solarCity) return;
    _solarCity = i;
    _save(_kSolarCity, i);
  }

  /// 改用目前位置：只要求概略位置權限。[ask]＝false 時不跳權限詢問（啟動時靜默更新經度）。
  /// 成功回傳 null；失敗回傳原因（serviceOff／denied／unavailable）。
  Future<String?> useGpsLocation({bool ask = true}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return 'serviceOff';
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied && ask) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return 'denied';
      final pos = await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)),
          );
      _gpsLon = pos.longitude;
      await _prefs?.setDouble(_kSolarLon, pos.longitude);
      if (_solarCity != solarGps) {
        solarCityIndex = solarGps;
      } else {
        notifyListeners();
      }
      return null;
    } catch (_) {
      return 'unavailable';
    }
  }

  /// 啟動時：若設定為目前位置，靜默更新經度（不跳權限詢問；取不到就沿用上次的經度）。
  Future<void> refreshGps() async {
    if (_solarCity == solarGps) await useGpsLocation(ask: false);
  }
}

/// 時區時差與夏令時間（HANDOFF §12）：由「某一時刻的當地時差」推出標準時差，不必內建時區資料。
///
/// 夏令時間是「前後都會回到較小時差」的一段時間；時區永久改變（例如新加坡 1982 年改 +8）只有一邊較小，不算。
/// 標準時差＝往前約 9 個月與往後約 9 個月的最小時差，兩者取大（且不超過當下時差）。
class ZoneClock {
  ZoneClock(this._offsetAt);

  /// 當地鐘面時差（含夏令時間）；App 用裝置時區，測試可換成固定規則。
  final Duration Function(DateTime utc) _offsetAt;

  static const _step = 28, _count = 10; // 28 天 × 10＝280 天，涵蓋最長約 8 個月的夏令時間
  final _std = <int, Duration>{};

  Duration wall(DateTime t) => _offsetAt(t.toUtc());

  /// 標準時差（扣掉夏令時間）。
  Duration standard(DateTime t) {
    final utc = t.toUtc();
    final cur = _offsetAt(utc);
    final day = utc.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
    if (_std.length > 4000) _std.clear();
    final base = _std[day] ??= () {
      final noon = DateTime.fromMillisecondsSinceEpoch(day * Duration.millisecondsPerDay, isUtc: true);
      Duration low(int sign) {
        var m = _offsetAt(noon.add(Duration(days: sign * _step)));
        for (var i = 2; i <= _count; i++) {
          final o = _offsetAt(noon.add(Duration(days: sign * _step * i)));
          if (o < m) m = o;
        }
        return m;
      }

      final before = low(-1), after = low(1);
      return before > after ? before : after;
    }();
    return base < cur ? base : cur;
  }

  /// 該時刻是否為夏令時間。
  bool isDst(DateTime t) => wall(t) > standard(t);

  /// 時區換了（出國）就清掉推算結果。
  void reset() => _std.clear();
}

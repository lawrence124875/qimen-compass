import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_compass/flutter_compass.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../app/settings/app_settings.dart';
import '../app/theme/app_theme.dart';
import '../engine/engine.dart' hide Element;
import '../l10n/l10n.dart';
import 'building_facing.dart';
import 'city_sheet.dart';
import 'compass_intro.dart';
import 'compass_math.dart';
import 'declination.dart';
import 'lock_notice.dart';
import 'north_mode_selector.dart';
import 'north_mode_sheet.dart';
import '../app/services.dart';
import '../features/map/map_page.dart';
import '../features/personal/profile.dart';
import '../features/bazhai/bazhai_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../shared/widgets/result_card.dart';

/// 奇門羅盤（HANDOFF §4）：八門盤依手機朝向反向旋轉，對準現實方位。
class CompassPage extends StatefulWidget {
  const CompassPage({super.key, this.modeSwitch});

  /// 羅盤分頁的「羅盤⇄地圖」切換鈕（放在標題列）；null 時標題列顯示地圖按鈕。
  final Widget? modeSwitch;

  /// 其他頁（例：此刻頁「用羅盤找」）指定要找的門，羅盤建立時取用一次。
  static Door? pendingTarget;

  @override
  State<CompassPage> createState() => _CompassPageState();
}

class _CompassPageState extends State<CompassPage> with WidgetsBindingObserver {
  static const _engine = ShiJiaEngine();

  final _field = MagneticMonitor();
  final _gyro = GyroLock();
  final _subs = <StreamSubscription<dynamic>>[];
  Timer? _ticker;

  double? _magHeading; // 平滑後的磁北方位角

  /// 方向更新（每秒數十次）：只重畫盤面與前方文字，不重建整頁。其他資訊跟著每秒一次的計時器更新。
  final _turn = ValueNotifier<int>(0);
  double? _accuracyDeg;
  bool _noSensor = false;
  double _tilt = 0;

  /// 是否加上磁偏角（真北與建築座向模式，且已取得磁偏角）。
  bool _trueNorth = false;
  NorthMode _mode = NorthMode.trueNorth;
  BuildingFacing? _building;
  DateTime? _wallAt; // 最近一次「對牆」的時間
  double _gyroRate = 0; // 陀螺儀角速度（rad/s，平滑）：判斷對牆時是否靜止
  bool _bldMagnetic = false; // 建築座向輸出磁北（地圖牆向為真北，扣磁偏角）
  double? _declination;
  bool _locating = false;

  late QimenChart _chart;
  QimenChart? _nextChart;
  DateTime? _nextAt;
  bool _showNext = false;
  Door? _target = CompassPage.pendingTarget;

  /// 本命吉方（依今年年盤排序）與目前要找的本命吉方宮（與 [_target] 擇一）。
  List<DirectionVerdict> _natal = const [];
  int? _palaceTarget;
  Door? _lastAhead;
  bool _wasAligned = false;

  // 與首頁同一套排盤設定（定元法、子時、真太陽時）。
  /// 盤面用哪一種盤（時／日／月／年）；時盤以外不做換盤倒數。
  PanUnit _unit = PanUnit.hour;

  /// 八宅圖層（HANDOFF §13，免費）：用自己的命卦為八個扇區著色。[_bzKua] 為 null＝缺生日或性別。
  static const _kBz = 'qm_compass_bazhai';
  bool _bzOn = false;
  int? _bzKua;
  BaZhaiStar? _lastBz;

  Future<void> _loadBz() async {
    final prefs = await SharedPreferences.getInstance();
    final p = await Profile.load();
    final b = p?.birthInstant;
    final kua = b == null || p?.male == null
        ? null
        : BaZhai.kuaOf(b, male: p!.male!, settings: AppSettings.instance.timeSettingsAt(b));
    if (!mounted) return;
    setState(() {
      _bzOn = prefs.getBool(_kBz) ?? false;
      _bzKua = kua;
    });
  }

  Future<void> _setBz(bool on) async {
    setState(() => _bzOn = on);
    await (await SharedPreferences.getInstance()).setBool(_kBz, on);
  }

  QimenChart _computeAt(DateTime t) => _engine.compute(t,
      settings: AppSettings.instance.timeSettingsAt(t), method: AppSettings.instance.juMethod, unit: _unit);

  @override
  void initState() {
    super.initState();
    CompassPage.pendingTarget = null;
    _refreshCharts();
    _loadPrefs();
    _loadNatal();
    _loadBz();
    WidgetsBinding.instance.addObserver(this);
    Profile.changed.addListener(_onProfile);
    AppSettings.instance.addListener(_onSettings);
    _listen();
  }

  void _onProfile() {
    _loadNatal();
    _loadBz();
  }

  void _onSettings() {
    setState(_refreshCharts);
    _onProfile();
  }

  /// 進背景停感測器與計時（省電）；回來重新開始。中斷期間陀螺儀沒有累計，鎖定與對牆要重做。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _stop();
    } else if (state == AppLifecycleState.resumed && _ticker == null) {
      setState(() {
        if (_gyro.locked) {
          _gyro.unlock();
          _wallAt = null;
          showLockLost();
        }
        _magHeading = null;
        _refreshCharts();
      });
      _listen();
    }
  }

  void _stop() {
    _ticker?.cancel();
    _ticker = null;
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  void _listen() {
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final at = _nextAt;
      if (at != null && !DateTime.now().isBefore(at)) _refreshCharts();
      setState(() {}); // 倒數
    });

    final compass = FlutterCompass.events;
    if (compass == null) {
      _noSensor = true;
    } else {
      _subs.add(compass.listen((e) {
        final h = e.heading;
        if (h == null) {
          if (!_noSensor) setState(() => _noSensor = true);
          return;
        }
        final first = _noSensor || _magHeading == null;
        _noSensor = false;
        _magHeading = smoothHeading(_magHeading, h);
        final m = e.magneticField; // iOS：已校正磁場
        if (m != null) _field.addStrength(m);
        _accuracyDeg = e.accuracy;
        if (first) {
          setState(() {}); // 從「等待中」變成有方向
        } else {
          _turn.value++;
        }
      }, onError: (_) => setState(() => _noSensor = true)));
    }
    // iOS 的 sensors_plus 磁力計是未校正原始值（含機身與 MagSafe 偏差，常達數百 μT），不能拿來判斷干擾；
    // iOS 改用羅盤事件附帶的已校正磁場（CompassEvent.magneticField）。
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      _subs.add(magnetometerEventStream(samplingPeriod: SensorInterval.uiInterval)
          .listen((e) => _field.add(e.x, e.y, e.z), onError: (_) {}));
    }
    _subs.add(gyroscopeEventStream(samplingPeriod: SensorInterval.gameInterval)
        .listen((e) {
      _gyro.update(e.z, DateTime.now());
      _gyroRate = _gyroRate * 0.8 + math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z) * 0.2;
    }, onError: (_) {}));
    _subs.add(accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval)
        .listen((e) => _tilt = tiltDegrees(e.x, e.y, e.z), onError: (_) {}));
  }

  Future<void> _loadNatal() async {
    final p = await Profile.load();
    if (!mounted) return;
    if (p == null) return setState(() => _natal = const []);
    final s = AppSettings.instance;
    final at = p.birthInstant;
    final natal = const PersonalEngine().natal(at, settings: s.timeSettingsAt(at), method: s.juMethod);
    final now = DateTime.now();
    final year = _engine.compute(now, settings: s.timeSettingsAt(now), method: s.juMethod, unit: PanUnit.year);
    if (mounted) setState(() => _natal = natalLuckyIn(natal, year));
  }

  Future<void> _loadPrefs() async {
    final p = await CompassPrefs.load();
    final mode = await BuildingStore.mode(p.trueNorth);
    final bldMag = await BuildingStore.magneticBasis();
    if (!mounted) return;
    if (mode == NorthMode.building) await _loadBuilding();
    if (!mounted) return;
    setState(() {
      _mode = mode;
      _bldMagnetic = bldMag;
      _declination = p.declination;
      _trueNorth = mode != NorthMode.magnetic && p.declination != null;
      if (p.fieldUt != null) _field.setExpected(p.fieldUt!);
    });
    // 已開真北：背景重新取位置更新磁偏角與當地磁場（出國時自動換成當地數值）
    if (_trueNorth) {
      Declination.locate().then((r) {
        if (!mounted || r.degrees == null) return;
        setState(() {
          _declination = r.degrees;
          if (r.fieldUt != null) _field.setExpected(r.fieldUt!);
        });
        CompassPrefs.saveNorth(_mode == NorthMode.trueNorth, r.degrees, r.fieldUt);
      });
    }
    if (!p.introSeen) {
      await CompassPrefs.markIntroSeen();
      if (mounted) await showCompassIntro(context);
    }
    // 預設真北：還沒算過磁偏角就在看完引導後取位置；被拒或失敗會退回磁北並提示
    if (mounted && mode != NorthMode.magnetic && p.declination == null) await _setMode(mode);
  }

  void _refreshCharts() {
    final now = DateTime.now();
    _chart = _computeAt(now);
    _nextAt = _unit == PanUnit.hour ? nextChartChange(now, _computeAt) : null;
    _nextChart = _nextAt == null ? null : _computeAt(_nextAt!.add(const Duration(seconds: 1)));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Profile.changed.removeListener(_onProfile);
    AppSettings.instance.removeListener(_onSettings);
    _stop();
    _turn.dispose();
    super.dispose();
  }

  /// 建築座向模式的真北方向：對牆後用陀螺儀；對牆前用磁力計＋磁偏角估計。
  double? get _buildingTrue {
    if (_gyro.locked) return _gyro.heading;
    final h = _magHeading;
    return h == null ? null : normalizeDeg(h + (_declination ?? 0));
  }

  /// 目前顯示用的基準是否為磁北。
  bool get _showsMagnetic => switch (_mode) {
        NorthMode.magnetic => true,
        NorthMode.trueNorth => !_trueNorth,
        NorthMode.building => _bldMagnetic && _declination != null,
      };

  double? get _heading {
    if (_mode == NorthMode.building) {
      final t = _buildingTrue;
      if (t == null) return null;
      return _showsMagnetic ? normalizeDeg(t - _declination!) : t;
    }
    if (_gyro.locked) return _gyro.heading; // 鎖定時已含北方基準
    final h = _magHeading;
    if (h == null) return null;
    return _trueNorth && _declination != null ? normalizeDeg(h + _declination!) : h;
  }

  QimenChart get _shown => _showNext && _nextChart != null ? _nextChart! : _chart;

  Future<void> _loadBuilding() async {
    final list = await BuildingStore.load();
    final sel = await BuildingStore.selected();
    final b = list.where((x) => x.id == sel).firstOrNull ?? list.firstOrNull;
    if (!mounted) return;
    setState(() {
      if (b?.id != _building?.id || b?.wall != _building?.wall) {
        if (_mode == NorthMode.building) _gyro.unlock();
        _wallAt = null;
      }
      _building = b;
      // 建築座向：以該地點的座標算磁偏角與當地磁場（沒有定位、在室內也準，全球通用）
      if (_mode == NorthMode.building && b?.lat != null && b?.lon != null) {
        _declination = Declination.at(b!.lat!, b.lon!);
        _field.setExpected(Declination.fieldAt(b.lat!, b.lon!));
        _trueNorth = true;
      }
    });
  }

  /// 沒有定位時手選城市：以城市座標算磁偏角（磁偏角跨百公里才差約 1°，城市已夠準）。
  Future<void> _pickCity() async {
    final place = await pickCity(context);
    if (place == null || !mounted) return;
    final dec = Declination.at(place.lat, place.lon);
    final ut = Declination.fieldAt(place.lat, place.lon);
    setState(() {
      _declination = dec;
      _field.setExpected(ut);
      if (_mode == NorthMode.magnetic) _mode = NorthMode.trueNorth;
      _trueNorth = true;
    });
    BuildingStore.saveMode(_mode);
    CompassPrefs.saveNorth(_mode == NorthMode.trueNorth, dec, ut);
  }

  Future<void> _openNorthSheet() async {
    final m = await showNorthModeSheet(context, _mode);
    if (!mounted) return;
    if (m != null && m != _mode) {
      await _setMode(m);
    } else {
      await _loadBuilding(); // 地點可能被選換、編輯或刪除
    }
  }

  /// 切換北方基準。真北、建築座向需要磁偏角：還沒算過就取一次位置；
  /// 選真北但定位失敗時退回磁北並提示（建築座向只是對牆前的估計少修幾度，照常使用）。
  Future<void> _setMode(NorthMode m) async {
    setState(() {
      _mode = m;
      _gyro.unlock();
      _wallAt = null;
    });
    BuildingStore.saveMode(m);
    if (m == NorthMode.building) await _loadBuilding();
    if (!mounted) return;
    final wantDecl = m != NorthMode.magnetic;
    if (!wantDecl || _declination != null) {
      setState(() => _trueNorth = wantDecl && _declination != null);
      CompassPrefs.saveNorth(m == NorthMode.trueNorth, null);
      return;
    }
    setState(() => _locating = true);
    final r = await Declination.locate();
    if (!mounted) return;
    setState(() {
      _locating = false;
      _declination = r.degrees;
      _trueNorth = r.degrees != null;
      if (r.fieldUt != null) _field.setExpected(r.fieldUt!);
      if (!_trueNorth && m == NorthMode.trueNorth) _mode = NorthMode.magnetic;
    });
    BuildingStore.saveMode(_mode);
    CompassPrefs.saveNorth(_mode == NorthMode.trueNorth, r.degrees, r.fieldUt);
    if (r.error != null && m == NorthMode.trueNorth) {
      final l = context.l10n;
      final msg = switch (r.error!) {
        DeclinationError.serviceOff => l.compassLocationOff,
        DeclinationError.denied => l.compassLocationDenied,
        DeclinationError.unavailable => l.compassLocationFailed,
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(label: l.compassPickCity, onPressed: _pickCity),
      ));
    }
  }

  /// 對牆：手機平放、長邊貼牆，取最接近目前大約方向的牆向（每 90° 一個），改用陀螺儀維持。
  /// 已對過牆時以陀螺儀方向估計（不受室內磁場影響），順便修正漂移。
  void _alignWall() {
    final b = _building;
    if (b == null) return;
    final l = context.l10n;
    void tell(String m) =>
        ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(m)));
    // 防呆：要平放、靜止才準
    if (_tilt > 12) return tell(l.compassAlignNotFlat);
    if (_gyroRate > 0.15) return tell(l.compassAlignNotStill);
    final est = _buildingTrue ?? b.wall;
    final snapped = snapToWall(est, b.wall);
    setState(() {
      _gyro.lock(snapped);
      _wallAt = DateTime.now();
    });
    HapticFeedback.mediumImpact();
    // 磁場正常時，對牆結果應和指南針接近；差太多可能是沒貼好、選錯地點或對到 90° 外的牆
    final mag = _magHeading;
    if (_field.status == FieldStatus.ok && mag != null) {
      final off = turnDelta(normalizeDeg(mag + (_declination ?? 0)), snapped).abs();
      if (off > 20) tell(l.compassAlignCheck(off.round()));
    }
  }

  void _rotate90(int dir) {
    final h = _gyro.heading;
    if (h == null) return;
    setState(() => _gyro.lock(h + 90.0 * dir));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final chart = _shown;
    return Scaffold(
      appBar: AppBar(title: widget.modeSwitch ?? Text(l.compassTitle), actions: [
        // 地圖模式（HANDOFF §12 P2）；在羅盤分頁時改由標題列切換
        if (widget.modeSwitch == null && AppServices.of(context).featureEnabled('map'))
          TextButton.icon(
            icon: const Icon(Icons.map_outlined),
            label: Text(l.mapTitle),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MapPage())),
          ),
        IconButton(
          icon: const Icon(Icons.info_outline),
          tooltip: l.compassIntroInfo,
          onPressed: () => showCompassIntro(context),
        ),
      ]),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth > box.maxHeight && box.maxWidth > 600;
          final bzOn = _bzOn && _bzKua != null && AppServices.of(context).featureEnabled('bazhai');
          final stars = bzOn ? BaZhai.starsOf(_bzKua!) : null;
          final dial = RepaintBoundary(
            child: ValueListenableBuilder<int>(
              valueListenable: _turn,
              builder: (context, _, __) {
                final heading = _heading;
                return CompassDial(
                    chart: chart,
                    heading: heading ?? 0,
                    target: _target,
                    targetPalace: _palaceTarget,
                    live: heading != null,
                    bazhai: stars);
              },
            ),
          );
          final panel = _panel(context, chart);
          if (wide) {
            return Row(children: [
              Expanded(child: Padding(padding: const EdgeInsets.all(16), child: Center(child: dial))),
              Expanded(child: ListView(padding: const EdgeInsets.all(16), children: panel)),
            ]);
          }
          // 盤面固定在上方，下方設定與資訊獨立捲動
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: SizedBox(
                height: math.min(math.min(box.maxWidth - 32, 420.0), box.maxHeight * 0.48),
                child: Center(child: dial),
              ),
            ),
            const Divider(height: 1),
            Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: panel)),
          ]);
        }),
      ),
    );
  }

  /// 前方是哪個門、方位角（跟著方向即時更新）。
  Widget _ahead(BuildContext context, QimenChart chart) {
    final l = context.l10n;
    final lang = L10n.language;
    final theme = Theme.of(context);
    final heading = _heading;
    final widgets = <Widget>[];
    if (heading != null) {
      final door = doorAtBearing(chart, heading);
      // 轉到吉門時輕震一下
      if (door != _lastAhead) {
        if (_lastAhead != null && door.luck == Luck.good) HapticFeedback.lightImpact();
        _lastAhead = door;
      }
      widgets.add(Center(
        child: ToneLabel(
          tone: toneOfLuck(door.luck),
          iconSize: 26,
          text: l.compassAhead(QimenTerms.door(door, lang), _luckLabel(l, door.luck)),
          style: theme.textTheme.titleLarge,
        ),
      ));
      if (_bzOn && _bzKua != null && AppServices.of(context).featureEnabled('bazhai')) {
        final star = BaZhai.starsOf(_bzKua!)[palaceAtBearing(heading)]!;
        if (star != _lastBz) {
          if (_lastBz != null && star.good) HapticFeedback.selectionClick();
          _lastBz = star;
        }
        widgets.add(Text(l.bzAhead(l.bzStarName(star), l.bzGrade(star)),
            textAlign: TextAlign.center, style: theme.textTheme.titleMedium?.copyWith(color: context.qm.luck(star.luck))));
      }
      widgets.add(Text(
          '${_dirLabel(l, palaceAtBearing(heading))} ${heading.round()}° · ${_showsMagnetic ? l.compassMagneticNorth : l.compassTrueNorth}',
          textAlign: TextAlign.center, style: theme.textTheme.bodyMedium));
    } else {
      widgets.add(Text(_noSensor ? l.compassNoSensor : l.compassWaiting, textAlign: TextAlign.center));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: widgets);
  }

  /// 找門／找本命吉方時的轉向提示（跟著方向即時更新）。
  Widget _guide(BuildContext context, QimenChart chart) {
    final targetBearing = _target != null
        ? doorBearing(chart, _target!)
        : (_palaceTarget != null ? palaceBearing[_palaceTarget!] : null);
    final heading = _heading;
    if (targetBearing == null || heading == null) return const SizedBox.shrink();
    final l = context.l10n;
    final delta = turnDelta(heading, targetBearing);
    final aligned = delta.abs() <= 10;
    if (aligned && !_wasAligned) HapticFeedback.mediumImpact();
    _wasAligned = aligned;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        if (!aligned) Icon(delta < 0 ? Icons.rotate_left : Icons.rotate_right, size: 32),
        if (aligned) Icon(Icons.check_circle, size: 32, color: context.qm.good),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            aligned
                ? l.compassAligned(_target != null ? QimenTerms.door(_target!, L10n.language) : _dirLabel(l, _palaceTarget!))
                : (delta < 0 ? l.compassTurnLeft(delta.abs().round()) : l.compassTurnRight(delta.round())),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      ]),
    );
  }

  Widget _live(Widget Function(BuildContext) build) =>
      RepaintBoundary(child: ValueListenableBuilder<int>(valueListenable: _turn, builder: (context, _, __) => build(context)));

  List<Widget> _panel(BuildContext context, QimenChart chart) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final widgets = <Widget>[_live((c) => _ahead(c, chart))];

    // 盤：時／日／月／年
    widgets.add(const SizedBox(height: 8));
    widgets.add(SegmentedButton<PanUnit>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(value: PanUnit.hour, label: Text(l.unitHour)),
        ButtonSegment(value: PanUnit.day, label: Text(l.unitDay)),
        ButtonSegment(value: PanUnit.month, label: Text(l.unitMonth)),
        ButtonSegment(value: PanUnit.year, label: Text(l.unitYear)),
      ],
      selected: {_unit},
      onSelectionChanged: (v) => setState(() {
        _unit = v.first;
        _showNext = false;
        _refreshCharts();
      }),
    ));

    // 八宅圖層開關（缺生日或性別時提示先設定，不猜）
    if (AppServices.of(context).featureEnabled('bazhai')) {
      widgets.add(SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l.bzCompassLayer),
        subtitle: Text(_bzKua == null
            ? l.bzCompassNeedProfile
            : '${l.bzKua(bzGuaHanzi(_bzKua!), '$_bzKua')}・${l.bzGroup(_bzKua!)}'),
        value: _bzOn && _bzKua != null,
        onChanged: (v) async {
          if (_bzKua == null) {
            final p = await Profile.load();
            if (!mounted) return;
            if (p == null) {
              await editProfile(context, null);
            } else {
              final g = await pickGender(context, p.male);
              if (g != null) await p.withGender(g).save();
            }
            await _loadBz();
            if (_bzKua != null) await _setBz(true);
            return;
          }
          await _setBz(v);
        },
      ));
    }

    // 北方基準：三個按鈕直接放在盤面下方，附一行說明；「?」開完整說明與地點管理
    widgets.add(const SizedBox(height: 8));
    widgets.add(NorthModeSelector(
      feature: NorthFeature.compass,
      mode: _mode,
      busy: _locating,
      onChanged: (m, _) => m == _mode ? _loadBuilding() : _setMode(m),
    ));
    // 狀態提示
    final notes = <String>[];
    switch (_field.status) {
      case FieldStatus.outOfRange:
        notes.add(l.compassInterference(_field.strength!.round()));
      case FieldStatus.unstable:
        notes.add(l.compassUnstable);
      case FieldStatus.ok:
      case FieldStatus.unknown:
        break;
    }
    final acc = effectiveAccuracy(accuracyFromDegrees(_accuracyDeg), _field.status);
    if (needsCalibration(acc, _field.status)) {
      notes.add(l.compassCalibrate);
    }
    if (_tilt > 25) notes.add(l.compassKeepFlat);
    widgets.add(const SizedBox(height: 8));
    widgets.add(Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 4, children: [
      Chip(label: Text(l.compassAccuracy(_accuracyLabel(l, acc))), visualDensity: VisualDensity.compact),
      if (_field.strength != null)
        Chip(label: Text('${_field.strength!.round()} μT'), visualDensity: VisualDensity.compact),
    ]));
    if (_gyro.locked) notes.clear();
    final disturbed = _field.status == FieldStatus.outOfRange || _field.status == FieldStatus.unstable;
    if (disturbed && !_gyro.locked && _mode != NorthMode.building) {
      widgets.add(Card(
        color: theme.colorScheme.tertiaryContainer,
        child: ListTile(
          dense: true,
          leading: Icon(Icons.apartment, color: theme.colorScheme.onTertiaryContainer),
          title: Text(l.compassInterferenceSuggest, style: TextStyle(color: theme.colorScheme.onTertiaryContainer)),
          trailing: Icon(Icons.chevron_right, color: theme.colorScheme.onTertiaryContainer),
          onTap: _locating ? null : _openNorthSheet,
        ),
      ));
    }
    for (final n in notes) {
      widgets.add(Card(
        color: theme.colorScheme.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Text(n, textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.onErrorContainer)),
        ),
      ));
    }

    // 室內鎖定（房間內金屬、家電多：先在門口或陽台鎖定，再走到房間中心）
    widgets.add(const SizedBox(height: 8));
    if (_mode == NorthMode.building) {
      widgets.add(_buildingPanel(context));
    } else {
    widgets.add(SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(l.compassLock),
      subtitle: Text(_gyro.locked ? l.compassLockOn : l.compassLockHint),
      value: _gyro.locked,
      onChanged: _heading == null && !_gyro.locked
          ? null
          : (on) => setState(() {
                final h = _heading; // 按下當時的方向
                if (on && h != null) _gyro.lock(h);
                if (!on) _gyro.unlock();
              }),
    ));
    }

    // 北方基準
    widgets.add(const SizedBox(height: 8));
    if (_mode != NorthMode.magnetic) {
      widgets.add(Center(
        child: TextButton.icon(
          icon: const Icon(Icons.location_city_outlined, size: 18),
          label: Text(l.compassPickCity),
          onPressed: _locating ? null : _pickCity,
        ),
      ));
    }
    if (_trueNorth && _declination != null) {
      widgets.add(Text(l.compassDeclination(_declination!.toStringAsFixed(1)),
          textAlign: TextAlign.center, style: theme.textTheme.bodySmall));
    }

    // 找吉門
    widgets.add(const SizedBox(height: 16));
    widgets.add(Text(l.compassFindDoor, style: theme.textTheme.titleMedium));
    widgets.add(Wrap(spacing: 6, runSpacing: 4, children: [
      for (final d in const [Door.kai, Door.xiu, Door.sheng, Door.du, Door.jingScene, Door.si, Door.jing, Door.shang])
        ChoiceChip(
          showCheckmark: false,
          avatar: Icon(toneOfLuck(d.luck).icon, size: 16, color: context.qm.luck(d.luck)),
          label: Text(d.zh),
          selected: _target == d,
          selectedColor: context.qm.luck(d.luck).withValues(alpha: 0.3),
          onSelected: (on) => setState(() {
            _target = on ? d : null;
            if (on) _palaceTarget = null;
          }),
        ),
    ]));
    // 本命吉方（免費）：本命盤生扶你的方位，依今年年盤排序。
    if (_natal.isNotEmpty) {
      widgets.add(const SizedBox(height: 8));
      widgets.add(Text(l.compassNatal, style: theme.textTheme.titleSmall));
      widgets.add(Text(l.compassNatalHint, style: theme.textTheme.bodySmall?.copyWith(color: context.qm.textMuted)));
      widgets.add(Wrap(spacing: 6, runSpacing: 4, children: [
        for (final v in _natal)
          ChoiceChip(
            showCheckmark: false,
            avatar: Icon(Icons.person_pin_circle_outlined, size: 16, color: context.qm.primary),
            label: Text(_dirLabel(l, v.palace)),
            selected: _palaceTarget == v.palace,
            onSelected: (on) => setState(() {
              _palaceTarget = on ? v.palace : null;
              if (on) _target = null;
            }),
          ),
      ]));
    }
    widgets.add(_live((c) => _guide(c, chart)));

    // 下個時辰
    widgets.add(const SizedBox(height: 16));
    final at = _nextAt;
    if (at != null) {
      final left = at.difference(DateTime.now());
      final hh = left.inHours, mm = left.inMinutes % 60, ss = left.inSeconds % 60;
      final cd = '${hh > 0 ? '$hh:' : ''}${mm.toString().padLeft(2, '0')}:${ss.toString().padLeft(2, '0')}';
      widgets.add(Text(l.compassCountdown(cd), style: theme.textTheme.titleMedium));
      widgets.add(SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l.compassPreviewNext),
        subtitle: Text(l.compassNextFrom(
            '${at.toLocal().hour.toString().padLeft(2, '0')}:${at.toLocal().minute.toString().padLeft(2, '0')}')),
        value: _showNext,
        onChanged: (v) => setState(() => _showNext = v),
      ));
      final next = _nextChart;
      if (next != null) {
        widgets.add(Text(
          [
            for (final d in const [Door.kai, Door.xiu, Door.sheng])
              '${d.zh} ${_dirLabel(l, next.palaceOfDoor(d))}',
          ].join('　'),
          style: theme.textTheme.bodyMedium,
        ));
      }
    }
    widgets.add(const SizedBox(height: 16));
    widgets.add(Text(l.homeDisclaimer, style: theme.textTheme.bodySmall, textAlign: TextAlign.center));
    return widgets;
  }

  Widget _buildingPanel(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final b = _building;
    final at = _wallAt;
    final drift = at != null && DateTime.now().difference(at) >= wallDriftAfter;
    final status = at == null
        ? l.compassAlignWallHint
        : (drift ? l.compassAlignDrift : l.compassAlignedAgo(DateTime.now().difference(at).inMinutes));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.apartment),
            const SizedBox(width: 8),
            Expanded(
              child: Text(b == null ? l.compassBuildingNone : '${b.name} · ${l.buildingWall(b.wall.round())}',
                  style: theme.textTheme.titleSmall),
            ),
            TextButton(onPressed: _locating ? null : _openNorthSheet, child: Text(l.buildingChange)),
          ]),
          const SizedBox(height: 4),
          Text(status,
              style: theme.textTheme.bodyMedium?.copyWith(color: drift ? theme.colorScheme.error : null)),
          const SizedBox(height: 8),
          FilledButton.icon(
            icon: const Icon(Icons.border_left),
            label: Text(l.compassAlignWall),
            onPressed: b == null ? null : _alignWall,
          ),
          const SizedBox(height: 8),
          Row(children: [
            Text(l.compassBasis, style: theme.textTheme.bodyMedium),
            const SizedBox(width: 8),
            Expanded(
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: false, label: Text(l.compassTrueNorth)),
                  ButtonSegment(value: true, label: Text(l.compassMagneticNorth)),
                ],
                selected: {_bldMagnetic},
                onSelectionChanged: (s) {
                  setState(() => _bldMagnetic = s.first);
                  BuildingStore.saveMagneticBasis(s.first);
                },
              ),
            ),
          ]),
          if (_gyro.locked)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(child: Text(l.compassOff90, style: theme.textTheme.bodySmall)),
              TextButton.icon(onPressed: () => _rotate90(-1), icon: const Icon(Icons.rotate_left), label: const Text('90°')),
              TextButton.icon(onPressed: () => _rotate90(1), icon: const Icon(Icons.rotate_right), label: const Text('90°')),
            ]),
        ]),
      ),
    );
  }
}

String _luckLabel(AppLocalizations l, Luck luck) => switch (luck) {
      Luck.good => l.luckGood,
      Luck.neutral => l.luckNeutral,
      Luck.bad => l.luckBad,
    };

String _accuracyLabel(AppLocalizations l, CompassAccuracy a) => switch (a) {
      CompassAccuracy.high => l.accuracyHigh,
      CompassAccuracy.medium => l.accuracyMedium,
      CompassAccuracy.low => l.accuracyLow,
      CompassAccuracy.unknown => l.accuracyUnknown,
    };

String _dirLabel(AppLocalizations l, int palace) => switch (palace) {
      1 => l.dirN,
      8 => l.dirNE,
      3 => l.dirE,
      4 => l.dirSE,
      9 => l.dirS,
      2 => l.dirSW,
      7 => l.dirW,
      6 => l.dirNW,
      _ => '',
    };

/// 羅盤盤面：八宮扇形依 [heading] 反向旋轉；上方固定指針。
/// 羅盤盤面（八門扇形隨方向轉、指針固定朝上）；地圖頁也疊同一個盤面。
class CompassDial extends StatelessWidget {
  const CompassDial(
      {super.key,
      required this.chart,
      required this.heading,
      this.target,
      this.targetPalace,
      required this.live,
      this.backdrop,
      this.bazhai});

  /// 八宅圖層：宮位 → 八星；有值時扇區改依八星吉凶著色、主字改成星名。
  final Map<int, BaZhaiStar>? bazhai;

  /// 盤面底色（疊在地圖上時用半透明底色讓字看得清楚）。
  final Color? backdrop;

  final QimenChart chart;
  final double heading;
  final Door? target;

  /// 要找的宮（本命吉方）；與 [target] 擇一。
  final int? targetPalace;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(
        painter: _DialPainter(
          chart: chart,
          heading: heading,
          target: target,
          targetPalace: targetPalace,
          qm: context.qm,
          line: theme.colorScheme.outline,
          text: theme.colorScheme.onSurface,
          accent: theme.colorScheme.primary,
          dirs: {for (final p in palaceBearing.keys) p: '${_dirLabel(l, p)}·${palaceElement[p]!.zh}'},
          live: live,
          backdrop: backdrop,
          bazhai: bazhai == null ? null : {for (final e in bazhai!.entries) e.key: (bzHanzi(e.value), e.value.luck)},
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.chart,
    required this.heading,
    required this.target,
    this.targetPalace,
    required this.qm,
    required this.line,
    required this.text,
    required this.accent,
    required this.dirs,
    required this.live,
    this.backdrop,
    this.bazhai,
  });

  /// 宮位 → （星名漢字、吉凶）。
  final Map<int, (String, Luck)>? bazhai;
  final Color? backdrop;
  final QimenChart chart;
  final double heading;
  final Door? target;
  final int? targetPalace;
  final QmPalette qm;
  final Color line, text, accent;
  final Map<int, String> dirs;
  final bool live;

  static double _rad(double deg) => deg * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 14;
    final inner = r * 0.34;
    // 目標宮與是否已對準（±10°）：對準時目標扇形與中央改成吉色實心色塊。
    final tp = target != null ? chart.palaceOfDoor(target!) : targetPalace;
    final aligned = live && tp != null && turnDelta(heading, palaceBearing[tp]!).abs() <= 10;

    if (backdrop != null) canvas.drawCircle(c, r + 12, Paint()..color = backdrop!);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(_rad(-heading));

    final border = Paint()
      ..style = PaintingStyle.stroke
      ..color = line
      ..strokeWidth = 1;
    for (final e in palaceBearing.entries) {
      final p = chart[e.key];
      final door = p.door!;
      final bz = bazhai?[e.key];
      final color = qm.luck(bz?.$2 ?? door.luck);
      final start = _rad(e.value - 22.5 - 90);
      final sweep = _rad(45);
      final isTarget = e.key == tp;
      final fill = Paint()
        ..color = isTarget && aligned ? qm.good.withValues(alpha: 0.8) : color.withValues(alpha: isTarget ? 0.45 : 0.16);
      final path = Path()
        ..arcTo(Rect.fromCircle(center: Offset.zero, radius: r), start, sweep, true)
        ..arcTo(Rect.fromCircle(center: Offset.zero, radius: inner), start + sweep, -sweep, false)
        ..close();
      canvas.drawPath(path, fill);
      canvas.drawPath(path, border);
      if (isTarget) {
        canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..color = aligned ? qm.good : color
              ..strokeWidth = aligned ? 5 : 3);
      }

      // 文字沿半徑排列，字頭朝外。
      canvas.save();
      canvas.rotate(_rad(e.value));
      _text(canvas, bz?.$1 ?? door.zh, Offset(0, -r * 0.62), r * 0.13, color, bold: true);
      _text(canvas, '${p.name}${e.key}', Offset(0, -r * 0.83), r * 0.075, text);
      _text(canvas, dirs[e.key]!, Offset(0, -r * 0.43), r * 0.07, text.withValues(alpha: 0.7));
      canvas.restore();
    }
    // 北方記號
    canvas.drawCircle(Offset(0, -r - 7), 4, Paint()..color = const Color(0xFFC0392B));
    canvas.restore();

    // 中央與固定指針
    canvas.drawCircle(c, inner, Paint()..color = aligned ? qm.good.withValues(alpha: 0.35) : accent.withValues(alpha: 0.08));
    final pointer = Path()
      ..moveTo(c.dx, c.dy - r - 12)
      ..lineTo(c.dx - 9, c.dy - r + 8)
      ..lineTo(c.dx + 9, c.dy - r + 8)
      ..close();
    canvas.drawPath(pointer, Paint()..color = live ? accent : line);
    canvas.drawLine(
        c,
        Offset(c.dx, c.dy - inner),
        Paint()
          ..color = live ? accent : line
          ..strokeWidth = 2);
    _text(canvas, '${chart.hour}', c.translate(0, -inner * 0.25), inner * 0.3, text, bold: true);
    _text(canvas, '${chart.dun.zh}${chart.ju}局', c.translate(0, inner * 0.3), inner * 0.2, text);
  }

  /// 排好版的文字：盤面跟著方向一直重畫，字不變就不重排。
  static final _texts = <(String, double, FontWeight, Color, bool), TextPainter>{};

  static TextPainter _layout(String s, double fs, FontWeight weight, Color color, {bool halo = false}) {
    if (_texts.length > 400) _texts.clear();
    return _texts[(s, fs, weight, color, halo)] ??= TextPainter(
      text: TextSpan(
          text: s,
          style: TextStyle(
              fontSize: fs,
              fontWeight: weight,
              fontFamily: kSans,
              fontFamilyFallback: kFontFallback,
              color: halo ? null : color,
              foreground: halo
                  ? (Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = fs * 0.22
                    ..strokeJoin = StrokeJoin.round
                    ..color = color)
                  : null)),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  void _text(Canvas canvas, String s, Offset at, double size, Color color, {bool bold = false}) {
    // 疊在地圖上時：字放大、加粗，並先畫一圈底色描邊，任何地圖底圖上都看得清楚
    final onMap = backdrop != null;
    final fs = onMap ? size * 1.15 : size;
    final weight = bold || onMap ? FontWeight.w700 : FontWeight.w400;
    void draw(TextPainter p) => p.paint(canvas, at - Offset(p.width / 2, p.height / 2));
    if (onMap) draw(_layout(s, fs, weight, backdrop!.withValues(alpha: 1), halo: true));
    draw(_layout(s, fs, weight, onMap ? color.withValues(alpha: 1) : color));
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.heading != heading || old.chart != chart || old.target != target || old.targetPalace != targetPalace || old.qm != qm || old.live != live || old.backdrop != backdrop || old.bazhai?.length != bazhai?.length;
}

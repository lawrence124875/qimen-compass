import 'package:flutter/material.dart';

import '../../features/bazhai/bazhai_page.dart';
import '../../features/course/course_page.dart';
import '../../features/house/facing_page.dart';
import '../../features/house/house_page.dart';
import '../../features/map/move_page.dart';
import '../../features/personal/annual_report_page.dart';
import '../../features/personal/profile.dart';
import '../../features/records/record_list_page.dart';
import '../../features/widget/widget_settings_page.dart';
import '../../l10n/l10n.dart';
import '../../shared/premium/onboard_trial.dart';
import '../../shared/premium/usage_gate.dart';
import '../services.dart';
import '../settings/app_settings.dart';
import '../theme/app_theme.dart';
import '../widgets/other_apps.dart';
import 'settings_page.dart';

/// 「我的」分頁：生日、年度運勢報告、宅盤、朝向、搬家、紀錄、課程、設定。本命盤、合盤在「盤面」分頁。
class MePage extends StatelessWidget {
  const MePage({super.key});

  /// 開啟訂閱功能：免費版完整體驗一次，之後開訂閱頁（沒訂閱就不開）。
  static Future<void> openPremium(BuildContext context, String feature, WidgetBuilder builder) async {
    final access = await requirePremium(context, feature: feature);
    if (access == PremiumAccess.titleOnly || !context.mounted) return;
    if (access == PremiumAccess.preview) {
      await OnboardTrial.arm(AppServices.of(context), from: feature); // 第一次完整體驗：離開時提示新手試用
      if (!context.mounted) return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: builder));
  }

  /// 「先給等級、詳解要訂閱」的功能（搬家、宅盤、合盤；HANDOFF §10）：免費版第一次完整體驗，之後 locked＝true。
  static Future<void> openPeek(BuildContext context, String feature, Widget Function(bool locked) builder) async {
    final access = await peekPremium(context, feature: feature);
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => builder(access == PremiumAccess.titleOnly)));
  }

  static Future<void> open(BuildContext context, WidgetBuilder builder) => Navigator.of(context).push(MaterialPageRoute<void>(builder: builder));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = AppServices.of(context);
    final qm = context.qm;
    Widget tile(IconData icon, String title, String sub, VoidCallback onTap) => Card(
          child: ListTile(
            leading: Icon(icon, color: qm.primary),
            title: Text(title),
            subtitle: Text(sub),
            trailing: const Icon(Icons.chevron_right),
            onTap: onTap,
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(l.tabMe)),
      // 用 SingleChildScrollView＋Column，不用 ListView：ListView 會回收畫面外的項目、靠記住的位置算總長，
      // 上方項目在畫面外變高（字型放大、Remote Config 晚到多出一格）時，最下面 LC Lab 會被底部列蓋住、拉上去又彈回（iOS 實機，2026-12-08）。
      // 這頁項目少，全部一次排版，總長永遠準確。
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const _BirthTile(), // 生日（本命、個人運共用）：免費也能隨時修改
            if (s.featureEnabled('annual_report'))
              tile(Icons.auto_awesome_outlined, l.annualTitle, l.annualSub, () => AnnualReportPage.open(context)),
            if (s.featureEnabled('move'))
              tile(Icons.local_shipping_outlined, l.moveTitle, l.moveSub, () => openPeek(context, 'move', (locked) => MovePage(locked: locked))),
            if (s.featureEnabled('house'))
              tile(Icons.home_work_outlined, l.homeHouse, l.meHouseSub, () => openPeek(context, 'house', (locked) => HousePage(locked: locked))),
            if (s.featureEnabled('bazhai'))
              tile(Icons.explore_outlined, l.bzTitle, l.bzSub, () => openPeek(context, 'bazhai', (locked) => BaZhaiPage(locked: locked))),
            if (s.featureEnabled('facing'))
              tile(Icons.bed_outlined, l.facingTitle, l.facingSub, () => openPremium(context, 'facing', (_) => const FacingPage())),
            if (s.featureEnabled('records')) tile(Icons.bookmarks_outlined, l.recordsTitle, l.meRecordsSub, () => open(context, (_) => const RecordListPage())),
            if (s.featureEnabled('course')) tile(Icons.school_outlined, l.homeCourse, l.meCourseSub, () => open(context, (_) => const CoursePage())),
            if (s.featureEnabled('widget'))
              tile(Icons.widgets_outlined, l.widgetSettingsTitle, l.widgetSettingsSub, () => open(context, (_) => const WidgetSettingsPage())),
            tile(Icons.settings_outlined, l.settingsTitle, l.meSettingsSub, () => open(context, (_) => const SettingsPage())),
            const OtherAppsSection(),
          ]),
        ),
      ),
    );
  }
}

/// 「我的」最上方的生日卡：顯示目前生日，點了直接修改。
class _BirthTile extends StatefulWidget {
  const _BirthTile();

  @override
  State<_BirthTile> createState() => _BirthTileState();
}

class _BirthTileState extends State<_BirthTile> {
  Profile? _p;

  @override
  void initState() {
    super.initState();
    Profile.changed.addListener(_load);
    _load();
  }

  void _load() => Profile.load().then((p) {
        if (mounted) setState(() => _p = p);
      });

  @override
  void dispose() {
    Profile.changed.removeListener(_load);
    super.dispose();
  }

  static String _d(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = _p;
    return Card(
      child: ListTile(
        leading: Icon(Icons.cake_outlined, color: context.qm.primary),
        title: Text(p == null ? l.profileTitle : l.zeshiBirthSet(_d(p.birthDate))),
        subtitle: p == null
            ? Text(l.profileNeedBirth.replaceAll('\n', ' '))
            : (AppSettings.instance.dstDeductedAt(p.birthInstant) ? Text(l.dstDeducted) : null),
        trailing: const Icon(Icons.edit_calendar_outlined),
        onTap: () async {
          final np = await editProfile(context, p);
          if (np != null && mounted) setState(() => _p = np);
        },
      ),
    );
  }
}

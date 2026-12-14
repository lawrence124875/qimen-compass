import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/core/monetization/free_limits.dart';
import 'package:qimen_compass/shared/premium/onboard_trial.dart';
import 'package:qimen_compass/shared/premium/trial_prompt.dart';

void main() {
  test('試用提示：第 3、7 天各一次，已顯示不重複', () {
    const days = [3, 7];
    expect(TrialPrompt.due(daysSinceInstall: 2, days: days, shown: const []), isNull);
    expect(TrialPrompt.due(daysSinceInstall: 3, days: days, shown: const []), 3);
    expect(TrialPrompt.due(daysSinceInstall: 5, days: days, shown: const [3]), isNull);
    expect(TrialPrompt.due(daysSinceInstall: 7, days: days, shown: const [3]), 7);
    expect(TrialPrompt.due(daysSinceInstall: 10, days: days, shown: const []), 7);
    expect(TrialPrompt.due(daysSinceInstall: 10, days: const [0, 0], shown: const []), isNull);
  });

  test('試用提示：新手提示顯示過 → 第 3 天跳過、第 7 天照常', () {
    const days = [3, 7];
    expect(TrialPrompt.due(daysSinceInstall: 3, days: days, shown: const [], onboardShown: true), isNull);
    expect(TrialPrompt.due(daysSinceInstall: 6, days: days, shown: const [], onboardShown: true), isNull);
    expect(TrialPrompt.due(daysSinceInstall: 7, days: days, shown: const [], onboardShown: true), 7);
    expect(TrialPrompt.due(daysSinceInstall: 9, days: days, shown: const [7], onboardShown: true), isNull);
  });

  test('新手試用：只在免費版、開關開、沒跳過、也還沒跳過天數提示時準備', () {
    bool arm({bool enabled = true, bool premium = false, bool shownBefore = false, List<int> days = const []}) =>
        OnboardTrial.shouldArm(enabled: enabled, premium: premium, shownBefore: shownBefore, dayPromptsShown: days);
    expect(arm(), isTrue);
    expect(arm(shownBefore: true), isFalse); // 一輩子一次
    expect(arm(premium: true), isFalse);
    expect(arm(enabled: false), isFalse); // qm_onboard_trial = 0
    expect(arm(days: const [3]), isFalse); // 第 3 天提示已跳過：不再跳新手提示
  });

  test('免費限制：qm_onboard_trial 預設開、0 關閉、超出範圍用預設', () {
    expect(const FreeLimits().onboardTrial, isTrue);
    expect(FreeLimits.remoteDefaults['qm_onboard_trial'], 1);
    expect(FreeLimits.from((k, f) => k == 'qm_onboard_trial' ? 0 : f).onboardTrial, isFalse);
    expect(FreeLimits.from((k, f) => k == 'qm_onboard_trial' ? 5 : f).onboardTrial, isTrue);
  });

  test('免費限制：推播則數與試用天數可由 Remote Config 調整', () {
    const d = FreeLimits();
    expect(d.notifyPerDay, 1);
    expect((d.trialPromptDay1, d.trialPromptDay2), (3, 7));
    final l = FreeLimits.from((k, f) => switch (k) {
          'qm_free_notify_per_day' => 9, // 超出範圍用預設
          'qm_trial_prompt_day1' => 2,
          _ => f,
        });
    expect(l.notifyPerDay, 1);
    expect(l.trialPromptDay1, 2);
  });
}

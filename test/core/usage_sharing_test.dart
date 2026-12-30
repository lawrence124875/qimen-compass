import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/core/telemetry/usage_sharing.dart';

void main() {
  late List<bool> applied;
  late MemoryUsageSharingStore store;
  UsageSharing make({bool? choice, bool? consentRequired}) {
    applied = [];
    store = MemoryUsageSharingStore((choice: choice, consentRequired: consentRequired));
    return UsageSharing(initial: store.value, store: store, apply: (v) async => applied.add(v));
  }

  test('地區未知：先不蒐集；查不到就維持', () async {
    final u = make();
    expect(u.enabled.value, isFalse);
    expect(u.decided, isFalse);
    await u.regionChecked(null);
    expect(u.decided, isFalse);
    expect(applied, isEmpty);
  });

  test('歐洲：預設關，自己打開才開', () async {
    final u = make();
    await u.regionChecked(true);
    expect(u.enabled.value, isFalse);
    expect(applied, [false]);
    await u.set(true);
    expect(u.enabled.value, isTrue);
    expect(applied, [false, true]);
    expect(store.value, (choice: true, consentRequired: true));
  });

  test('其他地區：預設開，下次啟動直接沿用；可以關掉', () async {
    final u = make();
    await u.regionChecked(false);
    expect(u.enabled.value, isTrue);
    expect(applied, [true]);
    expect(UsageSharing.decide(store.value), isTrue);
    await u.set(false);
    await u.regionChecked(false);
    expect(u.enabled.value, isFalse);
  });

  test('沒選過的人換到歐洲：改成關', () async {
    final u = make(consentRequired: false);
    expect(u.enabled.value, isTrue);
    await u.regionChecked(true);
    expect(u.enabled.value, isFalse);
    expect(applied, [false]);
  });

  test('選過的人不受地區影響', () async {
    for (final c in [true, false]) {
      final u = make(choice: c);
      for (final r in [true, false]) {
        await u.regionChecked(r);
        expect(u.enabled.value, c);
      }
      expect(applied, isEmpty);
      expect(store.value.choice, c);
    }
  });

  test('舊版檔案的 enabled 視為使用者選過；新格式可還原', () {
    expect(FileUsageSharingStore.decode('{"enabled":false}'), (choice: false, consentRequired: null));
    expect(FileUsageSharingStore.decode('{"enabled":true}'), (choice: true, consentRequired: null));
    const s = (choice: null, consentRequired: true);
    expect(FileUsageSharingStore.decode(FileUsageSharingStore.encode(s)), s);
  });
}

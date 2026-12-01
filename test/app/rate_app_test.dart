import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/services/rate_app.dart';

void main() {
  test('評分邀請時機：用滿 5 天、安裝滿 7 天、距上次 120 天', () {
    expect(RateApp.due(usedDays: 4, daysSinceInstall: 30, daysSinceLast: null), isFalse);
    expect(RateApp.due(usedDays: 5, daysSinceInstall: 6, daysSinceLast: null), isFalse);
    expect(RateApp.due(usedDays: 5, daysSinceInstall: 7, daysSinceLast: null), isTrue);
    expect(RateApp.due(usedDays: 9, daysSinceInstall: 90, daysSinceLast: 30), isFalse);
    expect(RateApp.due(usedDays: 9, daysSinceInstall: 200, daysSinceLast: 120), isTrue);
  });
}

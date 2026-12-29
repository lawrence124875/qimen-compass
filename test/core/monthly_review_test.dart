import 'package:flutter_test/flutter_test.dart';
import 'package:qimen_compass/core/records/monthly_review.dart';
import 'package:qimen_compass/core/records/qimen_record.dart';

void main() {
  var n = 0;
  QimenRecord r(DateTime at, {RecordKind kind = RecordKind.divination, String? topic, RecordOutcome? o, DateTime? chartAt}) =>
      QimenRecord(
          id: '${n++}', createdAt: at, kind: kind, chartAt: chartAt ?? at, summary: '', outcome: o, meta: {if (topic != null) 'topic': topic});
  final now = DateTime(2026, 12, 29);
  const ok = RecordOutcome.matched, half = RecordOutcome.partly, no = RecordOutcome.notMatched;

  test('只算當月；符合 1、部分符合半', () {
    final v = MonthlyReview.of([
      r(DateTime(2026, 12, 1), topic: 'wealth', o: ok),
      r(DateTime(2026, 12, 2), topic: 'wealth', o: half),
      r(DateTime(2026, 12, 31, 23), topic: 'wealth', o: no),
      r(DateTime(2026, 11, 30, 23), topic: 'wealth', o: ok),
      r(DateTime(2025, 12, 5), topic: 'wealth', o: ok),
    ], now, now);
    expect(v.records, hasLength(3));
    expect(v.all.rate, 50);
    expect(v.best!.$1, 'div:wealth');
  });

  test('滿 3 則回饋才排名，取符合率最高', () {
    final v = MonthlyReview.of([
      r(DateTime(2026, 12, 1), topic: 'exam', o: ok),
      for (var i = 0; i < 3; i++) r(DateTime(2026, 12, 2), topic: 'love', o: ok),
      for (var i = 0; i < 4; i++) r(DateTime(2026, 12, 3), kind: RecordKind.zeshi, o: i == 0 ? ok : no),
    ], now, now);
    expect(v.best!.$1, 'div:love');
    expect(v.groups.first.$1, 'kind:zeshi');
    expect(MonthlyReview.of([r(DateTime(2026, 12, 1), topic: 'exam', o: ok)], now, now).best, isNull);
  });

  test('待填：還沒到時間的吉時不催', () {
    final v = MonthlyReview.of([
      r(DateTime(2026, 12, 20), kind: RecordKind.zeshi, chartAt: DateTime(2027, 1, 3)),
      r(DateTime(2026, 12, 20), kind: RecordKind.chart),
    ], now, now);
    expect(v.pending, hasLength(1));
    expect(v.all.rate, isNull);
  });
}

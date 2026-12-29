import 'qimen_record.dart';

/// 一群已回饋紀錄的統計。符合算 1、部分符合算半。
class ReviewTally {
  int matched = 0, partly = 0, notMatched = 0;

  int get judged => matched + partly + notMatched;

  /// 符合率（0–100）；沒有回饋時 null。
  int? get rate => judged == 0 ? null : ((matched + partly * 0.5) * 100 / judged).round();

  void add(RecordOutcome o) {
    switch (o) {
      case RecordOutcome.matched:
        matched++;
      case RecordOutcome.partly:
        partly++;
      case RecordOutcome.notMatched:
        notMatched++;
    }
  }
}

/// 每月應驗回顧：依紀錄「記下的月份」統計。純函式，可測試。
class MonthlyReview {
  MonthlyReview._(this.month, this.records, this.all, this.groups, this.pending);

  /// 該月 1 日。
  final DateTime month;

  /// 該月紀錄（新到舊）。
  final List<QimenRecord> records;
  final ReviewTally all;

  /// 分類（問事依事類 `div:<topic>`，其他依種類 `kind:<name>`）→ 統計，只含有回饋的，回饋多的在前。
  final List<(String, ReviewTally)> groups;

  /// 事情時間已過、還沒填結果的紀錄。
  final List<QimenRecord> pending;

  /// 每類至少幾則回饋才拿來比較，免得一則就變成 100%。
  static const minForRank = 3;

  static bool inMonth(QimenRecord r, DateTime m) => r.createdAt.year == m.year && r.createdAt.month == m.month;

  static String groupOf(QimenRecord r) {
    final topic = r.meta['topic'];
    return r.kind == RecordKind.divination && topic is String ? 'div:$topic' : 'kind:${r.kind.name}';
  }

  factory MonthlyReview.of(List<QimenRecord> source, DateTime month, DateTime now) {
    final list = source.where((r) => inMonth(r, month)).toList();
    final all = ReviewTally();
    final groups = <String, ReviewTally>{};
    for (final r in list) {
      final o = r.outcome;
      if (o == null) continue;
      all.add(o);
      (groups[groupOf(r)] ??= ReviewTally()).add(o);
    }
    return MonthlyReview._(
      DateTime(month.year, month.month),
      list,
      all,
      [for (final e in groups.entries) (e.key, e.value)]..sort((a, b) => b.$2.judged.compareTo(a.$2.judged)),
      list.where((r) => r.outcome == null && !r.chartAt.isAfter(now)).toList(),
    );
  }

  /// 符合率最高的分類（回饋滿 [minForRank] 則才算；同率取回饋多的）；沒有時 null。
  (String, ReviewTally)? get best {
    (String, ReviewTally)? out;
    for (final g in groups) {
      if (g.$2.judged < minForRank) continue;
      if (out == null || g.$2.rate! > out.$2.rate!) out = g;
    }
    return out;
  }
}

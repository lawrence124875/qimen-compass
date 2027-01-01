import SwiftUI
import WidgetKit

// 奇門羅盤 iOS 桌面小工具（對應 android_extra/kotlin/QimenWidgetProvider.kt）。
// App 開啟時預算 7 天資料存進 App Group（lib/features/widget/home_widget_sync.dart），
// 這裡依時間挑選並在每個時段交界排好 timeline，不需 App 在背景執行。
// 項目沿用 App「我的→桌面小工具」的各尺寸預設（qm_w_def）：小 1 項、中最多 3 項、大＝九宮盤＋最多 2 項，
// 或不顯示九宮盤（qm_w_def 的 board 為 0）、最多 6 項。

private let gold = Color(red: 0xC9 / 255, green: 0xA4 / 255, blue: 0x5C / 255)
private let ink = Color(red: 0xE8 / 255, green: 0xD9 / 255, blue: 0xB0 / 255)
private let muted = Color(red: 0xB8 / 255, green: 0xAC / 255, blue: 0x8C / 255)
private let bg = Color(red: 0x1C / 255, green: 0x1B / 255, blue: 0x22 / 255)
private let defaultItems = ["door", "door,next,color", "door,next"]

struct Row {
  let title: String
  let main: String
  let sub: String
  let countdown: Date?
  let url: URL?
}

struct Cell {
  let text: String
  let hi: Bool
}

struct QimenEntry: TimelineEntry {
  let date: Date
  let rows: [Row]
  let board: [Cell]?  // 1–9 宮；nil＝沒有（免費版顯示上鎖）
  let empty: String
  let boardLock: String
  var showBoard = true  // 大尺寸是否顯示九宮盤
}

private struct Store {
  private let d: UserDefaults?
  private let shared: [String: Any]?  // 沒有 App Group 時從鑰匙圈讀

  init() {
    d = QimenGroup.granted.flatMap { UserDefaults(suiteName: $0) }
    shared = d == nil ? QimenShared.load() : nil
  }

  func json(_ key: String) -> Any? {
    guard let s = d?.string(forKey: key) ?? shared?[key] as? String, let data = s.data(using: .utf8) else { return nil }
    return try? JSONSerialization.jsonObject(with: data)
  }

  var premium: Bool { d?.bool(forKey: "qm_w_premium") ?? (shared?["qm_w_premium"] as? Bool ?? false) }

  /// 沒有內容可顯示時的提示，代碼用來判斷卡在哪：
  /// W1＝讀不到 App 的資料（側載沒給共用權限）；W2＝可共用但 App 還沒存過；W3＝資料過期（超過 7 天沒開 App）。
  var emptyText: String {
    if d == nil && shared == nil { return "小工具讀不到 App 資料，請先開一次 App (W1)" }
    if items.isEmpty { return "請先開一次 App (W2)" }
    return (names["_empty"] ?? "打開 App 更新") + " (W3)"
  }

  var names: [String: String] { json("qm_w_names") as? [String: String] ?? [:] }
  var items: [String: [[String: Any]]] { json("qm_w_items") as? [String: [[String: Any]]] ?? [:] }
  var board: [[String: Any]] { json("qm_w_board") as? [[String: Any]] ?? [] }

  var showBoard: Bool { (json("qm_w_def") as? [String: String])?["board"] != "0" }

  func selected(_ size: Int) -> [String] {
    let def = json("qm_w_def") as? [String: String]
    let s = def?["\(size)"] ?? defaultItems[size]
    return s.split(separator: ",").map(String.init)
  }
}

private func ms(_ o: [String: Any], _ k: String) -> Double? {
  (o[k] as? NSNumber)?.doubleValue
}

private func pick(_ arr: [[String: Any]]?, _ t: Date) -> [String: Any]? {
  let now = t.timeIntervalSince1970 * 1000
  return arr?.first { (ms($0, "s") ?? 0) <= now && now < (ms($0, "e") ?? 0) }
}

private func url(_ s: String?) -> URL? {
  guard let s = s, !s.isEmpty else { return nil }
  return URL(string: s + (s.contains("?") ? "&" : "?") + "homeWidget")
}

private func entry(_ store: Store, _ size: Int, at t: Date) -> QimenEntry {
  let data = store.items
  let showBoard = store.showBoard
  let limit = size == 1 ? 3 : size == 2 ? (showBoard ? 2 : 6) : 1
  let rows: [Row] = store.selected(size).prefix(limit).compactMap { key in
    guard let o = pick(data[key], t) else { return nil }
    let c = ms(o, "c").map { Date(timeIntervalSince1970: $0 / 1000) }
    return Row(title: o["t"] as? String ?? "", main: o["m"] as? String ?? "", sub: o["b"] as? String ?? "",
               countdown: c.flatMap { $0 > t ? $0 : nil }, url: url(o["u"] as? String))
  }
  var board: [Cell]? = nil
  if size == 2, showBoard, store.premium, let b = pick(store.board, t),
     let cells = b["c"] as? [String] {
    let hi = (b["h"] as? NSNumber)?.intValue ?? 0
    board = cells.enumerated().map { Cell(text: $0.element, hi: $0.offset + 1 == hi) }
  }
  return QimenEntry(date: t, rows: rows, board: board, empty: store.emptyText,
                    boardLock: store.names["_boardLock"] ?? "", showBoard: showBoard)
}

struct Provider: TimelineProvider {
  func size(_ family: WidgetFamily) -> Int {
    switch family {
    case .systemMedium: return 1
    case .systemLarge, .systemExtraLarge: return 2
    default: return 0
    }
  }

  func placeholder(in context: Context) -> QimenEntry {
    QimenEntry(date: Date(), rows: [Row(title: "此刻吉門", main: "東南 開門", sub: "", countdown: nil, url: nil)],
               board: nil, empty: "", boardLock: "")
  }

  func getSnapshot(in context: Context, completion: @escaping (QimenEntry) -> Void) {
    completion(entry(Store(), size(context.family), at: Date()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<QimenEntry>) -> Void) {
    let store = Store()
    let now = Date()
    let size = size(context.family)
    // 下一天內所有時段交界（各項目的起訖）各排一筆
    let limit = now.addingTimeInterval(36 * 3600).timeIntervalSince1970 * 1000
    var marks = Set<Double>()
    let keys = store.selected(size)
    for k in keys { for o in store.items[k] ?? [] { for f in ["s", "e"] { if let v = ms(o, f) { marks.insert(v) } } } }
    if size == 2 { for o in store.board { for f in ["s", "e"] { if let v = ms(o, f) { marks.insert(v) } } } }
    let nowMs = now.timeIntervalSince1970 * 1000
    let times = marks.filter { $0 > nowMs && $0 <= limit }.sorted().prefix(40)
    var entries = [entry(store, size, at: now)]
    for v in times { entries.append(entry(store, size, at: Date(timeIntervalSince1970: v / 1000 + 1))) }
    let next = times.last.map { Date(timeIntervalSince1970: $0 / 1000 + 1) } ?? now.addingTimeInterval(3600)
    completion(Timeline(entries: entries, policy: .after(next)))
  }
}

struct RowView: View {
  let row: Row
  let big: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text(row.title).font(.system(size: 13)).foregroundColor(gold).lineLimit(1)
      Text(row.main).font(.system(size: big ? 21 : 18, weight: .semibold)).foregroundColor(ink)
        .lineLimit(2).minimumScaleFactor(0.6)
      if let c = row.countdown {
        Text(c, style: .timer).font(.system(size: 13).monospacedDigit()).foregroundColor(gold).lineLimit(1)
      }
      if !row.sub.isEmpty {
        Text(row.sub).font(.system(size: 13)).foregroundColor(muted).lineLimit(2).minimumScaleFactor(0.7)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct BoardView: View {
  let cells: [Cell]?
  let lock: String
  private let order = [[4, 9, 2], [3, 5, 7], [8, 1, 6]]  // 上南下北

  var body: some View {
    VStack(spacing: 3) {
      ForEach(0..<3, id: \.self) { r in
        HStack(spacing: 3) {
          ForEach(0..<3, id: \.self) { c in
            let p = order[r][c]
            let cell = cells?[p - 1]
            Text(cell?.text ?? (p == 5 ? lock : ""))
              .font(.system(size: 12)).foregroundColor(ink).multilineTextAlignment(.center)
              .lineLimit(3).minimumScaleFactor(0.6)
              .frame(maxWidth: .infinity, maxHeight: .infinity)
              .background(RoundedRectangle(cornerRadius: 4).fill(gold.opacity(cell?.hi == true ? 0.35 : 0.12)))
              .overlay(RoundedRectangle(cornerRadius: 4).stroke(gold, lineWidth: cell?.hi == true ? 1 : 0))
          }
        }
      }
    }
  }
}

struct QimenWidgetView: View {
  @Environment(\.widgetFamily) var family
  let entry: QimenEntry

  @ViewBuilder
  func item(_ r: Row, big: Bool) -> some View {
    if let u = r.url, family != .systemSmall {
      Link(destination: u) { RowView(row: r, big: big) }
    } else {
      RowView(row: r, big: big)
    }
  }

  @ViewBuilder
  func rows(big: Bool) -> some View {
    if entry.rows.isEmpty {
      Text(entry.empty).font(.system(size: 15)).foregroundColor(muted).minimumScaleFactor(0.7)
    }
    ForEach(Array(entry.rows.enumerated()), id: \.offset) { _, r in
      item(r, big: big)
    }
  }

  /// 不顯示九宮盤、4–6 項：排兩欄，單數時補一格空白對齊。
  var grid: some View {
    ForEach(Array(stride(from: 0, to: entry.rows.count, by: 2)), id: \.self) { i in
      HStack(alignment: .top, spacing: 10) {
        item(entry.rows[i], big: false)
        if i + 1 < entry.rows.count {
          item(entry.rows[i + 1], big: false)
        } else {
          Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
        }
      }
      .frame(maxHeight: .infinity, alignment: .top)
    }
  }

  var body: some View {
    Group {
      switch family {
      case .accessoryRectangular:
        if let r = entry.rows.first {
          VStack(alignment: .leading) {
            Text(r.title).font(.caption2)
            Text(r.main).font(.headline).lineLimit(1).minimumScaleFactor(0.6)
            if !r.sub.isEmpty { Text(r.sub).font(.caption2).lineLimit(1) }
          }
        } else {
          Text(entry.empty).font(.caption)
        }
      case .systemLarge, .systemExtraLarge:
        VStack(alignment: .leading, spacing: 8) {
          if entry.showBoard {
            BoardView(cells: entry.board, lock: entry.boardLock)
            HStack(alignment: .top, spacing: 8) { rows(big: false) }
          } else if entry.rows.count <= 3 {
            rows(big: true).frame(maxHeight: .infinity)
          } else {
            grid
          }
        }
      case .systemMedium:
        HStack(alignment: .top, spacing: 10) { rows(big: false) }
      default:
        VStack(alignment: .leading, spacing: 4) { rows(big: true) }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .widgetURL(URL(string: "qimen://travel?homeWidget"))
    .containerBackground(for: .widget) {
      if family == .accessoryRectangular { Color.clear } else { bg }
    }
  }
}

@main
struct QimenWidget: Widget {
  let kind = "QimenWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: Provider()) { e in
      QimenWidgetView(entry: e)
    }
    .configurationDisplayName("奇門羅盤")
    .description("此刻吉門、下個吉時、今日吉色…（項目在 App「我的→桌面小工具」設定）")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
  }
}

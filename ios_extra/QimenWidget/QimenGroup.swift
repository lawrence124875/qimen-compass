import Foundation
import Security

/// App 與小工具共用的 App Group 名稱。
/// 側載工具（Impactor 等）用免費 Apple ID 簽章時會把 group.com.lclab.qimen 改成 group.com.lclab.qimen.<TeamID>，
/// 所以從自己的 embedded.mobileprovision 讀實際名稱；讀不到才用原名。
/// 有些側載方式（免費 Apple ID＋Sideloadly）完全不給 App Group，這時改走 [QimenShared] 鑰匙圈。
enum QimenGroup {
  static let base = "group.com.lclab.qimen"

  /// 沒有 App Group 時 App 自己存資料用的一般 suite（小工具讀不到，另由 QimenShared 轉交）。
  static let localSuite = "com.lclab.qimen.widgetdata"

  /// embedded.mobileprovision 的 Entitlements（App Store 版沒有這個檔）。
  static let profile: [String: Any] = {
    guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
          let data = try? Data(contentsOf: url),
          let text = String(data: data, encoding: .isoLatin1),
          let start = text.range(of: "<?xml"),
          let end = text.range(of: "</plist>", range: start.upperBound..<text.endIndex),
          let plistData = String(text[start.lowerBound..<end.upperBound]).data(using: .isoLatin1),
          let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
    else { return [:] }
    return plist["Entitlements"] as? [String: Any] ?? [:]
  }()

  /// 簽章真的有權限的 App Group；nil＝這次安裝沒有 App Group。
  static let granted: String? = {
    let groups = profile["com.apple.security.application-groups"] as? [String] ?? []
    // 小工具另有 group.com.lclab.qimen.QimenWidget.<TeamID>；App 與小工具共有的是最短那個
    let mine = groups.filter { $0 == base || $0.hasPrefix(base + ".") }
      .filter { !$0.hasPrefix(base + ".QimenWidget") }
      .sorted { $0.count < $1.count }
    return (mine + [base]).first {
      FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil
    }
  }()

  static var id: String { granted ?? localSuite }
}

/// 沒有 App Group 時的備援：App 把小工具資料放進同一開發者帳號共用的鑰匙圈，小工具從那裡讀。
enum QimenShared {
  static let keys = ["qm_w_items", "qm_w_board", "qm_w_names", "qm_w_def", "qm_w_premium"]

  private static let query: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "com.lclab.qimen.widget",
    kSecAttrAccount as String: "data",
  ]

  /// App 端：有 App Group 就不用做。
  static func publish() {
    guard QimenGroup.granted == nil, let d = UserDefaults(suiteName: QimenGroup.localSuite) else { return }
    var values: [String: Any] = [:]
    for k in keys { if let v = d.object(forKey: k) { values[k] = v } }
    guard !values.isEmpty,
          let plist = try? PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0),
          let packed = try? (plist as NSData).compressed(using: .zlib) as Data
    else { return }
    SecItemDelete(query as CFDictionary)
    var item = query
    item[kSecValueData as String] = packed
    item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock  // 鎖定時小工具也要能讀
    var saved = false
    for g in QimenGroup.profile["keychain-access-groups"] as? [String] ?? [] {
      item[kSecAttrAccessGroup as String] = g
      if SecItemAdd(item as CFDictionary, nil) == errSecSuccess { saved = true }
    }
    if !saved {
      item[kSecAttrAccessGroup as String] = nil
      SecItemAdd(item as CFDictionary, nil)
    }
  }

  /// 小工具端：nil＝鑰匙圈也沒有共用到。
  static func load() -> [String: Any]? {
    var q = query
    q[kSecReturnData as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var out: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let packed = out as? Data,
          let plist = try? (packed as NSData).decompressed(using: .zlib) as Data
    else { return nil }
    return try? PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any]
  }
}

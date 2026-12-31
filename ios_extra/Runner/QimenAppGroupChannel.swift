import Flutter
import Foundation

/// Dart 端 QimenHomeWidget.ensureGroup() 用：groupId 回傳實際的 App Group 名稱；
/// publish 在沒有 App Group 時把資料轉交給小工具（鑰匙圈）。
enum QimenAppGroupChannel {
  static func register(_ registrar: FlutterPluginRegistrar?) {
    guard let registrar = registrar else { return }
    let ch = FlutterMethodChannel(name: "qimen/appgroup", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { call, result in
      switch call.method {
      case "groupId": result(QimenGroup.id)
      case "publish":
        QimenShared.publish()
        result(nil)
      default: result(FlutterMethodNotImplemented)
      }
    }
  }
}

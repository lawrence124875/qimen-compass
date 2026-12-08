import Flutter
import Foundation

/// Dart 端 QimenHomeWidget.ensureGroup() 用：回傳實際的 App Group 名稱。
enum QimenAppGroupChannel {
  static func register(_ registrar: FlutterPluginRegistrar?) {
    guard let registrar = registrar else { return }
    let ch = FlutterMethodChannel(name: "qimen/appgroup", binaryMessenger: registrar.messenger())
    ch.setMethodCallHandler { call, result in
      if call.method == "groupId" { result(QimenGroup.id) } else { result(FlutterMethodNotImplemented) }
    }
  }
}

import CoreLocation
import Flutter
import UIKit
import UserNotifications

/// Connects Dart (lib/services/native.dart) to `AlertEngine`.
final class NativeBridge: NSObject, FlutterStreamHandler {
  static let shared = NativeBridge()
  private let engine = AlertEngine.shared

  func connect(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "mycelia/native", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in self?.handle(call, result, channel) }
    FlutterEventChannel(name: "mycelia/location", binaryMessenger: messenger).setStreamHandler(self)
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult, _ channel: FlutterMethodChannel) {
    switch call.method {
    case "status":
      UNUserNotificationCenter.current().getNotificationSettings { s in
        DispatchQueue.main.async { result(["location": self.engine.access, "notifications": s.authorizationStatus == .authorized]) }
      }
    case "requestWhileUsing": engine.request(always: false) { result($0) }
    case "requestAlways": engine.request(always: true) { result($0) }
    case "requestNotifications":
      UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in DispatchQueue.main.async { result(ok) } }
    case "openSettings":
      if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
      result(nil)
    case "setTargets":
      guard let data = try? JSONSerialization.data(withJSONObject: call.arguments ?? []),
        let targets = try? JSONDecoder().decode([AlertTarget].self, from: data) else {
        return result(FlutterError(code: "targets", message: "The list of places could not be read", details: nil))
      }
      engine.setTargets(targets)
      result(nil)
    case "scheduleDays":
      engine.schedule(call.arguments as? [[String: Any]] ?? [])
      result(nil)
    case "takeOpened":
      engine.onOpened = { channel.invokeMethod("opened", arguments: $0) }
      result(engine.takeOpened())
    default: result(FlutterMethodNotImplemented)
    }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    engine.onPosition = { l in
      events([
        "lat": l.coordinate.latitude, "lon": l.coordinate.longitude, "accuracy": l.horizontalAccuracy,
        "altitude": l.verticalAccuracy > 0 ? l.altitude as Any : NSNull(),
      ])
    }
    engine.stream(true)
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    engine.stream(false)
    engine.onPosition = nil
    return nil
  }
}

import CoreLocation
import UIKit
import UserNotifications

/// Watches places in the background and posts notifications without starting Flutter.
final class AlertEngine: NSObject, CLLocationManagerDelegate, UNUserNotificationCenterDelegate {
  static let shared = AlertEngine()
  private static let refreshId = "mycelia.refresh"

  private let manager = CLLocationManager()
  private let defaults = UserDefaults.standard
  private var waiting: [(String) -> Void] = []
  private var streaming = false

  var onPosition: ((CLLocation) -> Void)?
  var onOpened: ((String) -> Void)?
  private var opened: String?

  private var targets: [AlertTarget] {
    get { defaults.data(forKey: "targets").flatMap { try? JSONDecoder().decode([AlertTarget].self, from: $0) } ?? [] }
    set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "targets") }
  }
  private var lastAlerts: [String: Double] {
    get { defaults.dictionary(forKey: "lastAlerts") as? [String: Double] ?? [:] }
    set { defaults.set(newValue, forKey: "lastAlerts") }
  }

  /// Must run on every launch: iOS may start the app only to deliver a region event.
  func start() {
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyBest
    manager.distanceFilter = 10
    UNUserNotificationCenter.current().delegate = self
    watch()
  }

  // MARK: Permission

  var access: String {
    switch manager.authorizationStatus {
    case .notDetermined: return "notAsked"
    case .authorizedAlways: return "always"
    case .authorizedWhenInUse: return "whileUsing"
    default: return "off"
    }
  }

  func request(always: Bool, done: @escaping (String) -> Void) {
    let status = manager.authorizationStatus
    if status == .notDetermined {
      waiting.append(done)
      if always { manager.requestAlwaysAuthorization() } else { manager.requestWhenInUseAuthorization() }
    } else if always, status == .authorizedWhenInUse, !defaults.bool(forKey: "askedAlways") {
      // iOS shows this question once and does not report a refusal, so answer
      // when the app is in front again.
      defaults.set(true, forKey: "askedAlways")
      waiting.append(done)
      manager.requestAlwaysAuthorization()
      DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
        guard UIApplication.shared.applicationState == .active else {
          self?.answerWhenActive()
          return
        }
        self?.answer()
      }
    } else {
      done(access)
    }
  }

  private func answerWhenActive() {
    var token: NSObjectProtocol?
    token = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
      if let token { NotificationCenter.default.removeObserver(token) }
      self?.answer()
    }
  }

  private func answer() {
    let all = waiting
    waiting = []
    all.forEach { $0(access) }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    if manager.authorizationStatus != .notDetermined { answer() }
    if streaming { manager.startUpdatingLocation() }
    watch()
  }

  // MARK: Position while the app is open

  func stream(_ on: Bool) {
    streaming = on
    if on {
      manager.startUpdatingLocation()
      if let here = manager.location { onPosition?(here) }
    } else {
      manager.stopUpdatingLocation()
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let here = locations.last, here.horizontalAccuracy >= 0 else { return }
    onPosition?(here)
    if UIApplication.shared.applicationState != .active { replan(here) }
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

  // MARK: Watching

  func setTargets(_ new: [AlertTarget]) {
    guard new != targets else { return }
    targets = new
    let ids = Set(new.map(\.id))
    lastAlerts = lastAlerts.filter { ids.contains($0.key) }
    watch()
  }

  private func watch() {
    guard manager.authorizationStatus == .authorizedAlways, !targets.isEmpty else {
      manager.monitoredRegions.forEach(manager.stopMonitoring)
      manager.stopMonitoringSignificantLocationChanges()
      return
    }
    manager.startMonitoringSignificantLocationChanges()
    if let here = manager.location { replan(here) } else { manager.requestLocation() }
  }

  private func replan(_ here: CLLocation) {
    guard manager.authorizationStatus == .authorizedAlways, !targets.isEmpty else { return }
    let lat = here.coordinate.latitude, lon = here.coordinate.longitude
    let plan = RegionPlanner.plan(targets, lat: lat, lon: lon)
    let limit = manager.maximumRegionMonitoringDistance
    var wanted = plan.targets.map { t -> CLCircularRegion in
      let r = CLCircularRegion(center: .init(latitude: t.lat, longitude: t.lon), radius: min(t.radius, limit), identifier: t.id)
      r.notifyOnExit = false
      return r
    }
    let refresh = CLCircularRegion(center: here.coordinate, radius: min(plan.refresh, limit), identifier: Self.refreshId)
    refresh.notifyOnEntry = false
    wanted.append(refresh)

    var keep = Set<String>()
    for case let old as CLCircularRegion in manager.monitoredRegions {
      if let same = wanted.first(where: { $0.identifier == old.identifier }), old.identifier != Self.refreshId,
        same.radius == old.radius, same.center.latitude == old.center.latitude, same.center.longitude == old.center.longitude {
        keep.insert(old.identifier)
      } else {
        manager.stopMonitoring(for: old)
      }
    }
    wanted.filter { !keep.contains($0.identifier) }.forEach(manager.startMonitoring)

    // iOS reports only crossings, so check places the phone is already inside.
    // With the app in front, the map shows them instead.
    if UIApplication.shared.applicationState != .active, here.horizontalAccuracy <= 200 {
      plan.targets.filter { RegionPlanner.isInside($0, lat: lat, lon: lon) }.forEach(alert)
    }
  }

  func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
    if let t = targets.first(where: { $0.id == region.identifier }) { alert(t) }
  }

  func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
    if region.identifier == Self.refreshId { watch() }
  }

  private func alert(_ t: AlertTarget) {
    let now = Date().timeIntervalSince1970
    guard RegionPlanner.mayAlert(t, last: lastAlerts[t.id], now: now) else { return }
    lastAlerts[t.id] = now
    let content = UNMutableNotificationContent()
    content.title = "Near \(t.title)"
    content.body = t.body
    content.sound = .default
    content.userInfo = ["open": t.id]
    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: t.id, content: content, trigger: nil))
  }

  // MARK: Good days

  func schedule(_ days: [[String: Any]]) {
    let center = UNUserNotificationCenter.current()
    center.getPendingNotificationRequests { old in
      center.removePendingNotificationRequests(withIdentifiers: old.map(\.identifier).filter { $0.hasPrefix("day|") })
      for d in days {
        guard let id = d["id"] as? String, let at = d["at"] as? Double, let title = d["title"] as? String, let body = d["body"] as? String,
          at > Date().timeIntervalSince1970 else { continue }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = ["open": id]
        let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: Date(timeIntervalSince1970: at))
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
      }
    }
  }

  // MARK: Notifications

  func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
    done([.banner, .list, .sound])
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
    if let id = response.notification.request.content.userInfo["open"] as? String {
      if let onOpened { onOpened(id) } else { opened = id }
    }
    done()
  }

  func takeOpened() -> String? {
    defer { opened = nil }
    return opened
  }
}

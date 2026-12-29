import Foundation

/// A place to watch, as written by the Dart side.
struct AlertTarget: Codable, Equatable {
  let id: String
  let lat: Double
  let lon: Double
  let radius: Double
  let title: String
  let body: String
  /// Seconds since 1970. A new place is quiet at first: you are standing there.
  let createdAt: Double
}

/// Decides what to monitor and when to alert. No iOS calls, so it can be tested alone.
enum RegionPlanner {
  /// iOS allows 20 regions for each app; one is kept for `refresh`.
  static let maxTargets = 19
  static let pause: Double = 12 * 60 * 60

  static func distance(_ aLat: Double, _ aLon: Double, _ bLat: Double, _ bLon: Double) -> Double {
    let d = Double.pi / 180
    let h = pow(sin((bLat - aLat) * d / 2), 2) + cos(aLat * d) * cos(bLat * d) * pow(sin((bLon - aLon) * d / 2), 2)
    return 2 * 6_371_000 * asin(min(1, sqrt(h)))
  }

  /// The nearest targets, measured to the edge of their alert distance, and how
  /// far the phone can move before the choice has to be made again.
  static func plan(_ all: [AlertTarget], lat: Double, lon: Double) -> (targets: [AlertTarget], refresh: Double) {
    let ranked = all.map { ($0, distance(lat, lon, $0.lat, $0.lon) - $0.radius) }.sorted { $0.1 < $1.1 }
    let chosen = Array(ranked.prefix(maxTargets))
    // Moving half the gap to the first one left out cannot reach it unseen.
    let reach = ranked.count > maxTargets ? ranked[maxTargets].1 / 2 : 50_000
    return (chosen.map { $0.0 }, min(max(reach, 300), 50_000))
  }

  static func isInside(_ t: AlertTarget, lat: Double, lon: Double) -> Bool {
    distance(lat, lon, t.lat, t.lon) <= t.radius
  }

  static func mayAlert(_ t: AlertTarget, last: Double?, now: Double) -> Bool {
    now - max(last ?? 0, t.createdAt) >= pause
  }
}

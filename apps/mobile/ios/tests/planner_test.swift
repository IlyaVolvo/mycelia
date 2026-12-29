// Run on a Mac: swiftc Runner/RegionPlanner.swift tests/planner_test.swift -o /tmp/planner && /tmp/planner
import Foundation

func target(_ i: Int, north: Double, radius: Double = 500, created: Double = 0) -> AlertTarget {
  AlertTarget(id: "\(i)", lat: 45 + north / 111_195, lon: -90, radius: radius, title: "t", body: "b", createdAt: created)
}

@main struct Tests {
  static func main() {
    var failed = 0
    func check(_ ok: Bool, _ name: String) {
      print(ok ? "ok   " : "FAIL ", name)
      if !ok { failed += 1 }
    }
    let many = (1...40).map { target($0, north: Double($0) * 1000) }.shuffled()
    let p = RegionPlanner.plan(many, lat: 45, lon: -90)
    check(p.targets.map(\.id) == (1...19).map(String.init), "nearest 19 are chosen, in order")
    check(abs(p.refresh - 9750) < 20, "replans halfway to the first place left out")
    // Whatever the direction, no unwatched place can be reached inside the refresh distance.
    let moved = RegionPlanner.plan(many, lat: 45 + 15_000 / 111_195, lon: -90)
    check(many.filter { t in !p.targets.contains(t) }.allSatisfy { RegionPlanner.distance(45 + p.refresh / 111_195, -90, $0.lat, $0.lon) > $0.radius }, "no unwatched place is missed before replanning")
    check(moved.targets.contains { $0.id == "20" }, "further along, the plan includes it")
    let edge = RegionPlanner.plan([target(1, north: 6000, radius: 5000)] + (2...20).map { target($0, north: 2000, radius: 200) }, lat: 45, lon: -90)
    check(edge.targets.first?.id == "1", "distance counts to the edge of the alert area")
    check(RegionPlanner.plan([target(1, north: 100)], lat: 45, lon: -90).refresh == 50_000, "few places: rarely replan")
    check(RegionPlanner.plan((1...25).map { target($0, north: 100) }, lat: 45, lon: -90).refresh == 300, "crowded: replan distance has a floor")
    let t = target(1, north: 0, created: 1000)
    check(!RegionPlanner.mayAlert(t, last: nil, now: 1000 + 3600), "a new place is quiet at first")
    check(RegionPlanner.mayAlert(t, last: nil, now: 1000 + 43200), "then it alerts")
    check(!RegionPlanner.mayAlert(t, last: 100_000, now: 100_000 + 43199), "12-hour pause")
    check(RegionPlanner.mayAlert(t, last: 100_000, now: 100_000 + 43200), "pause ends")
    check(RegionPlanner.isInside(target(1, north: 499), lat: 45, lon: -90) && !RegionPlanner.isInside(target(1, north: 502), lat: 45, lon: -90), "inside at the radius")
    exit(failed == 0 ? 0 : 1)
  }
}

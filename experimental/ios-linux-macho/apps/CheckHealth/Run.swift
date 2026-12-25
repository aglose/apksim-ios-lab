// A workout with a session, whose builder collects what comes into the store, and a route.
import CoreLocation
import HealthKit
import Observation
import SwiftUI

@MainActor @Observable final class Run: NSObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
  var state = "No workout"
  var live = "nothing yet"
  @ObservationIgnored var session: HKWorkoutSession?
  @ObservationIgnored var store: HKHealthStore!

  func start(_ store: HKHealthStore) async {
    self.store = store
    let c = HKWorkoutConfiguration()
    c.activityType = .running
    c.locationType = .outdoor
    do {
      let s = try HKWorkoutSession(healthStore: store, configuration: c)
      let b = s.associatedWorkoutBuilder()
      (session, s.delegate, b.delegate) = (s, self, self)
      b.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: c)
      precondition(b.dataSource!.typesToCollect.contains(HKQuantityType(.distanceWalkingRunning)))
      s.prepare()
      s.startActivity(with: .now)
      try await b.beginCollection(at: .now)
    } catch { state = "Failed: \(error)" }
  }
  func finish() async {
    guard let session else { return }
    let b = session.associatedWorkoutBuilder()
    do {
      session.stopActivity(with: .now)
      try await b.addMetadata([HKMetadataKeyIndoorWorkout: false])
      try await b.endCollection(at: .now)
      guard let w = try await b.finishWorkout() else { fatalError("no workout") }
      session.end()
      let route = HKWorkoutRouteBuilder(healthStore: store, device: nil)
      try await route.insertRouteData((0..<5).map {
        CLLocation(coordinate: .init(latitude: 52 + Double($0) / 1000, longitude: 13), altitude: 30, horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: .now + Double($0))
      })
      try await route.finishRoute(with: w, metadata: nil)
      let found = try await HKSampleQueryDescriptor(predicates: [.workout(HKQuery.predicateForWorkouts(with: .running))], sortDescriptors: []).result(for: store)
      precondition(found.contains(w) && w.workoutActivityType == .running && w.workoutActivities.count == 1)
      let routes = try await HKSampleQueryDescriptor(predicates: [.workoutRoute(HKQuery.predicateForObjects(from: w))], sortDescriptors: []).result(for: store)
      precondition(routes.count == 1 && routes[0].count == 5)
      var points: [CLLocation] = []
      for try await p in HKWorkoutRouteQueryDescriptor(routes[0]).results(for: store) { points.append(p) }
      let kcal = w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
      let pauses = (w.workoutEvents ?? []).filter { $0.type == .pause }.count
      precondition(w.duration <= w.endDate.timeIntervalSince(w.startDate) - (pauses > 0 ? 0.5 : 0), "\(w.duration)")
      live = "Saved \(Int(kcal)) kcal, \(pauses) pause, \(points.count) points"
    } catch { state = "Failed: \(error)" }
  }

  nonisolated func workoutSession(_ s: HKWorkoutSession, didChangeTo to: HKWorkoutSessionState, from: HKWorkoutSessionState, date: Date) {
    precondition(!Thread.isMainThread)
    let names: [HKWorkoutSessionState: String] = [.running: "Running", .paused: "Paused", .stopped: "Stopped", .ended: "Ended", .prepared: "Ready"]
    Task { @MainActor in state = names[s.state] ?? "?" }
  }
  nonisolated func workoutSession(_ s: HKWorkoutSession, didFailWithError error: any Error) {
    // What is documented for a session when a second one starts; two taps on the button do it.
    guard (error as? HKError)?.code == .errorAnotherWorkoutSessionStarted else { fatalError("\(error)") }
  }
  nonisolated func workoutBuilderDidCollectEvent(_ b: HKLiveWorkoutBuilder) {}
  nonisolated func workoutBuilder(_ b: HKLiveWorkoutBuilder, didCollectDataOf types: Set<HKSampleType>) {
    let kcal = b.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
    let pulse = b.statistics(for: HKQuantityType(.heartRate))?.averageQuantity()?.doubleValue(for: HKUnit(from: "count/min")) ?? 0
    Task { @MainActor in live = "\(Int(kcal)) kcal, \(Int(pulse)) bpm" }
  }
}

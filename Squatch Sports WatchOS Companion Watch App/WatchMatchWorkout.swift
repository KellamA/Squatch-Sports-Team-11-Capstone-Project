
// WatchMatchWorkout.swift
// Watch only. Runs a HealthKit basketball workout during a 1v1 match so watchOS keeps the app on
// screen between plays. The iPhone opens this app with HKHealthStore.startWatchApp(with:) when a
// match starts (see OneOnOne/WatchAppLauncher.swift); the start/stop rules are in
// MatchWorkoutSessionManager.swift.
//
// The workout is never saved to Apple Health: when the match ends the builder's data is discarded.
// The session is only there to keep the scoreboard visible.

import Foundation
import HealthKit
import WatchKit
import os

nonisolated private let logger = Logger(
    subsystem: "Adams.Squatch-Sports-Basketball-Training-WatchOS-Companion.watchkitapp",
    category: "MatchWorkout"
)

/// The watch app's match workout manager, following the match the iPhone sends.
enum WatchMatchWorkout {
    static let manager: MatchWorkoutSessionManager = {
        let manager = MatchWorkoutSessionManager(starter: HealthKitMatchWorkoutStarter())
        manager.observe(WorkoutConnectivity.shared.$match)
        return manager
    }()
}

/// Receives the workout launch from the iPhone and workout recovery after a crash.
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        // Start following the match right away, so a match already in progress keeps the app open.
        _ = WatchMatchWorkout.manager
    }

    /// The iPhone called startWatchApp(with:) because a 1v1 match started.
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        logger.info("Opened by the iPhone to start a match workout")
        WatchMatchWorkout.manager.startForLaunch()
    }

    /// The app quit while a workout was running; pick it up so it can be ended properly.
    func handleActiveWorkoutRecovery() {
        logger.info("Recovering a match workout after relaunch")
        WatchMatchWorkout.manager.recover()
    }
}

/// Creates HealthKit workout sessions for the manager.
final class HealthKitMatchWorkoutStarter: MatchWorkoutSessionStarting {
    private let healthStore = HKHealthStore()

    static func makeConfiguration() -> HKWorkoutConfiguration {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .basketball
        configuration.locationType = .indoor
        return configuration
    }

    func startSession(onStop: @escaping () -> Void, completion: @escaping (MatchWorkoutSession?) -> Void) {
        guard HKHealthStore.isHealthDataAvailable() else {
            logger.error("HealthKit is not available; the watch may go back to the watch face during the match")
            completion(nil)
            return
        }
        Task {
            guard await authorize() else {
                logger.error("No permission to run workouts; the watch may go back to the watch face during the match")
                completion(nil)
                return
            }
            do {
                let session = try HKWorkoutSession(healthStore: healthStore, configuration: Self.makeConfiguration())
                let workout = HealthKitMatchWorkout(session: session, healthStore: healthStore, isNew: true, onStop: onStop)
                workout.begin()
                completion(workout)
            } catch {
                logger.error("Could not create the match workout: \(error.localizedDescription)")
                completion(nil)
            }
        }
    }

    func recoverSession(onStop: @escaping () -> Void, completion: @escaping (MatchWorkoutSession?) -> Void) {
        healthStore.recoverActiveWorkoutSession { @Sendable session, error in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let session else {
                        if let error {
                            logger.error("Could not recover the match workout: \(error.localizedDescription)")
                        }
                        completion(nil)
                        return
                    }
                    completion(HealthKitMatchWorkout(session: session, healthStore: self.healthStore, isNew: false, onStop: onStop))
                }
            }
        }
    }

    /// Asks once for permission to run workouts. Nothing is read from Health.
    private func authorize() async -> Bool {
        let workoutType = HKObjectType.workoutType()
        if healthStore.authorizationStatus(for: workoutType) == .notDetermined {
            do {
                try await healthStore.requestAuthorization(toShare: [workoutType], read: [])
            } catch {
                logger.error("Health permission request failed: \(error.localizedDescription)")
            }
        }
        return healthStore.authorizationStatus(for: workoutType) == .sharingAuthorized
    }
}

/// One HealthKit workout session and its live builder.
final class HealthKitMatchWorkout: NSObject, MatchWorkoutSession, HKWorkoutSessionDelegate {
    private let session: HKWorkoutSession
    private let builder: HKLiveWorkoutBuilder
    private let onStop: () -> Void
    private var ended = false
    /// Holds this object while the session is ending: the manager has already let go of it, and the
    /// session's delegate reference is weak, but the builder still has to be discarded.
    private var keepAliveUntilEnded: HealthKitMatchWorkout?

    init(session: HKWorkoutSession, healthStore: HKHealthStore, isNew: Bool, onStop: @escaping () -> Void) {
        self.session = session
        self.builder = session.associatedWorkoutBuilder()
        self.onStop = onStop
        if isNew {
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: session.workoutConfiguration)
        }
        super.init()
        session.delegate = self
    }

    func begin() {
        let start = Date()
        session.startActivity(with: start)
        builder.beginCollection(withStart: start) { @Sendable _, error in
            if let error {
                logger.error("Could not start collecting the match workout: \(error.localizedDescription)")
            }
        }
        logger.info("Match workout started")
    }

    func end() {
        guard !ended else { return }
        keepAliveUntilEnded = self
        switch session.state {
        case .ended, .stopped:
            finish(at: Date())
        default:
            session.end()
        }
    }

    /// Ends collection and throws the workout away, so nothing is saved to Apple Health.
    private func finish(at date: Date) {
        guard !ended else { return }
        ended = true
        if session.state != .ended {
            session.end()
        }
        let builder = self.builder
        builder.endCollection(withEnd: date) { @Sendable _, _ in
            builder.discardWorkout()
        }
        logger.info("Match workout ended and discarded")
        onStop()
        keepAliveUntilEnded = nil
    }

    // MARK: - HKWorkoutSessionDelegate (called on a background queue)

    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession,
        didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState,
        date: Date
    ) {
        guard toState == .ended else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.finish(at: date)
            }
        }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        logger.error("Match workout failed: \(error.localizedDescription)")
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.finish(at: Date())
            }
        }
    }
}

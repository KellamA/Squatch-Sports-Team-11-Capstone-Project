
// WatchAppLauncher.swift
// iPhone only. Opens the Apple Watch app when a 1v1 match starts. HealthKit's startWatchApp(with:)
// launches the watch app with a workout configuration; the watch then runs a workout session,
// which keeps the scoreboard on screen between plays (see WatchMatchWorkout.swift on the watch).

import Foundation
import HealthKit
import WatchConnectivity
import os

nonisolated private let logger = Logger(
    subsystem: "Adams.Squatch-Sports-Basketball-Training-WatchOS-Companion",
    category: "WatchAppLauncher"
)

/// Opens the watch app for a match. HealthKit in the app, a fake in tests.
protocol WatchAppLaunching: AnyObject {
    func launchWatchApp()
}

/// Decides when to open the watch app: once for each new match, when it starts.
final class WatchMatchLaunchTrigger {
    private let launcher: WatchAppLaunching
    private var launchedMatchID: UUID?

    /// `current` is the match already in progress when the app starts. It does not open the watch:
    /// the app may have been launched in the background just to receive a play from the watch.
    init(launcher: WatchAppLaunching, current: WatchMatchSnapshot?) {
        self.launcher = launcher
        self.launchedMatchID = current?.matchID
    }

    /// Called with every change to the match in progress; nil when there is none.
    func matchDidChange(_ snapshot: WatchMatchSnapshot?) {
        guard let snapshot, snapshot.winner == nil, snapshot.matchID != launchedMatchID else { return }
        launchedMatchID = snapshot.matchID
        launcher.launchWatchApp()
    }
}

/// Opens the watch app with a basketball workout configuration through HealthKit.
/// Never blocks the match: if there is no watch, no HealthKit or no permission, it logs and returns.
final class HealthKitWatchAppLauncher: WatchAppLaunching {
    private let healthStore = HKHealthStore()

    func launchWatchApp() {
        guard HKHealthStore.isHealthDataAvailable() else {
            logger.info("HealthKit is not available; not opening the watch app")
            return
        }
        // Don't ask for Health permission on phones without the watch app.
        let session = WCSession.isSupported() ? WCSession.default : nil
        guard let session, session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else {
            logger.info("No paired Apple Watch with the app installed; not opening the watch app")
            return
        }

        Task {
            await authorizeIfNeeded()
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = .basketball
            configuration.locationType = .indoor
            healthStore.startWatchApp(with: configuration) { @Sendable success, error in
                if success {
                    logger.info("Opened the watch app for the match")
                } else {
                    logger.error("Could not open the watch app: \(error?.localizedDescription ?? "unknown error")")
                }
            }
        }
    }

    /// Asks once for permission to save workouts, which the watch needs to run one. If it is denied
    /// the watch app still opens, but watchOS may go back to the watch face between plays.
    private func authorizeIfNeeded() async {
        let workoutType = HKObjectType.workoutType()
        guard healthStore.authorizationStatus(for: workoutType) == .notDetermined else { return }
        do {
            try await healthStore.requestAuthorization(toShare: [workoutType], read: [])
        } catch {
            logger.error("Health permission request failed: \(error.localizedDescription)")
        }
    }
}


// MatchWorkoutSessionManager.swift
// Keeps a workout session running on the Apple Watch while a 1v1 match is played. A running
// workout keeps the watch app on screen between plays instead of going back to the watch face.
//
// This file holds only the start/stop rules, so it has no HealthKit code. The watch app runs it
// with real HealthKit sessions (Squatch Sports WatchOS Companion Watch App/WatchMatchWorkout.swift).
// It is also compiled into the iPhone app, only so the iPhone unit tests can check the rules.

import Foundation
import Combine

/// A running workout session: HealthKit on the watch, a fake in tests.
protocol MatchWorkoutSession: AnyObject {
    /// Ends the session and its workout builder. Safe to call more than once.
    func end()
}

/// Starts workout sessions. Completions and `onStop` are called on the main queue.
protocol MatchWorkoutSessionStarting {
    /// Starts a new session, or calls `completion(nil)` if it cannot (no permission, no HealthKit).
    /// `onStop` is called when the session ends for any reason, including the system ending it.
    func startSession(onStop: @escaping () -> Void, completion: @escaping (MatchWorkoutSession?) -> Void)

    /// Picks up a session that was running when the app quit unexpectedly, or calls `completion(nil)`.
    func recoverSession(onStop: @escaping () -> Void, completion: @escaping (MatchWorkoutSession?) -> Void)
}

final class MatchWorkoutSessionManager {
    enum State: Equatable {
        case idle
        case starting
        case running
    }

    /// Runs `action` after a delay and returns a function that cancels it.
    typealias Schedule = (_ delay: TimeInterval, _ action: @escaping () -> Void) -> () -> Void

    /// How long a session started by the iPhone (or recovered after a crash) waits for a match to arrive.
    static let defaultWaitForMatchTimeout: TimeInterval = 2 * 60
    /// How long a session runs without any match update before it is ended, in case the iPhone
    /// never says the match is over (it ran out of battery or went out of range).
    static let defaultIdleTimeout: TimeInterval = 30 * 60

    private(set) var state: State = .idle

    private let starter: MatchWorkoutSessionStarting
    private let schedule: Schedule
    private let waitForMatchTimeout: TimeInterval
    private let idleTimeout: TimeInterval

    private var session: MatchWorkoutSession?
    /// Whether the latest snapshot was a match still being played.
    private var hasActiveMatch = false
    private var currentMatchID: UUID?
    /// A match whose session could not start or was ended by the system. Plays in that match do not
    /// try again (that would fight the user's other workout); the iPhone launching the app does.
    private var gaveUpOnMatchID: UUID?
    /// Increases on every start and stop, so late callbacks from an old session are ignored.
    private var generation = 0
    private var cancelTimer: (() -> Void)?
    private var observation: AnyCancellable?

    init(
        starter: MatchWorkoutSessionStarting,
        waitForMatchTimeout: TimeInterval = MatchWorkoutSessionManager.defaultWaitForMatchTimeout,
        idleTimeout: TimeInterval = MatchWorkoutSessionManager.defaultIdleTimeout,
        schedule: @escaping Schedule = MatchWorkoutSessionManager.mainQueueSchedule
    ) {
        self.starter = starter
        self.waitForMatchTimeout = waitForMatchTimeout
        self.idleTimeout = idleTimeout
        self.schedule = schedule
    }

    /// Follows the match the iPhone sends (WorkoutConnectivity.$match on the watch).
    func observe<P: Publisher>(_ matches: P) where P.Output == WatchMatchSnapshot?, P.Failure == Never {
        observation = matches.sink { [weak self] snapshot in
            self?.matchDidChange(snapshot)
        }
    }

    /// The iPhone started a match and opened this app with a workout configuration.
    func startForLaunch() {
        gaveUpOnMatchID = nil
        if !hasActiveMatch {
            // The match usually arrives a moment later. If it never does, don't run forever.
            armTimer(waitForMatchTimeout)
        }
        if state == .idle {
            begin()
        }
    }

    /// The system relaunched the app while a workout was still running (after a crash or restart).
    /// The session is picked up and kept only if the match is still being played.
    func recover() {
        guard state == .idle else { return }
        if !hasActiveMatch {
            armTimer(waitForMatchTimeout)
        }
        state = .starting
        generation += 1
        let attempt = generation
        starter.recoverSession(
            onStop: { [weak self] in self?.sessionStopped(attempt: attempt) },
            completion: { [weak self] session in self?.sessionStarted(session, attempt: attempt, giveUpIfMissing: false) }
        )
    }

    /// Called with every match update from the iPhone; nil when there is no match.
    func matchDidChange(_ snapshot: WatchMatchSnapshot?) {
        if let snapshot, snapshot.winner == nil {
            hasActiveMatch = true
            currentMatchID = snapshot.matchID
            armTimer(idleTimeout)
            if state == .idle, gaveUpOnMatchID != snapshot.matchID {
                begin()
            }
            return
        }

        let wasActive = hasActiveMatch
        hasActiveMatch = false
        // A winner, or the match was saved, left or cancelled. A nil before any match was seen is
        // ignored: right after launch the iPhone's match may not have arrived yet.
        if snapshot != nil || wasActive {
            stop()
        }
    }

    /// Ends the session now, if one is running or starting.
    func stop() {
        cancelTimer?()
        cancelTimer = nil
        generation += 1
        let running = session
        session = nil
        state = .idle
        running?.end()
    }

    // MARK: - Private

    private func begin() {
        state = .starting
        generation += 1
        let attempt = generation
        starter.startSession(
            onStop: { [weak self] in self?.sessionStopped(attempt: attempt) },
            completion: { [weak self] session in self?.sessionStarted(session, attempt: attempt, giveUpIfMissing: true) }
        )
    }

    private func sessionStarted(_ newSession: MatchWorkoutSession?, attempt: Int, giveUpIfMissing: Bool) {
        guard attempt == generation, state == .starting else {
            // Stopped while it was starting.
            newSession?.end()
            return
        }
        guard let newSession else {
            state = .idle
            if giveUpIfMissing, hasActiveMatch {
                gaveUpOnMatchID = currentMatchID
            }
            if !hasActiveMatch {
                cancelTimer?()
                cancelTimer = nil
            }
            return
        }
        session = newSession
        state = .running
    }

    /// The session ended without `stop()`, e.g. the user started another workout.
    private func sessionStopped(attempt: Int) {
        guard attempt == generation else { return }
        cancelTimer?()
        cancelTimer = nil
        session = nil
        state = .idle
        if hasActiveMatch {
            gaveUpOnMatchID = currentMatchID
        }
    }

    private func armTimer(_ delay: TimeInterval) {
        cancelTimer?()
        cancelTimer = schedule(delay) { [weak self] in
            self?.cancelTimer = nil
            self?.stop()
        }
    }

    nonisolated static func mainQueueSchedule(_ delay: TimeInterval, _ action: @escaping () -> Void) -> () -> Void {
        let item = DispatchWorkItem {
            MainActor.assumeIsolated { action() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        return { item.cancel() }
    }
}

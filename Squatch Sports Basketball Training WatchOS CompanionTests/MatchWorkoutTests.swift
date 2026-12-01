//
//  MatchWorkoutTests.swift
//  Squatch Sports Basketball Training WatchOS CompanionTests
//
//  Keeping the watch app on screen during a 1v1 match (#36): when the iPhone opens the watch app,
//  and when the watch starts and ends its workout session. HealthKit is replaced by fakes.
//

import Combine
import Foundation
import Testing
@testable import Squatch_Sports_Basketball_Training_WatchOS_Companion

// MARK: - Fakes

@MainActor
private final class FakeWatchLauncher: WatchAppLaunching {
    var launches = 0
    /// What had been published to the watch at the time of each launch.
    var publishedAtLaunch: [WatchMatchSnapshot?] = []
    var published: () -> WatchMatchSnapshot?? = { nil }

    func launchWatchApp() {
        launches += 1
        publishedAtLaunch.append(published() ?? nil)
    }
}

@MainActor
private final class FakeSession: MatchWorkoutSession {
    var endCount = 0
    func end() { endCount += 1 }
}

/// Starts sessions on demand. With `autoComplete` it answers at once; otherwise the test calls `complete`.
@MainActor
private final class FakeStarter: MatchWorkoutSessionStarting {
    var autoComplete = true
    /// What a start returns; nil means it failed (no permission).
    var startSucceeds = true
    /// What a recovery finds.
    var recoverable: FakeSession?

    private(set) var starts = 0
    private(set) var sessions: [FakeSession] = []
    private var pending: [(MatchWorkoutSession?) -> Void] = []
    private var stopHandlers: [() -> Void] = []

    func startSession(onStop: @escaping () -> Void, completion: @escaping (MatchWorkoutSession?) -> Void) {
        starts += 1
        stopHandlers.append(onStop)
        if autoComplete {
            completion(makeSession())
        } else {
            pending.append(completion)
        }
    }

    func recoverSession(onStop: @escaping () -> Void, completion: @escaping (MatchWorkoutSession?) -> Void) {
        stopHandlers.append(onStop)
        if let recoverable { sessions.append(recoverable) }
        completion(recoverable)
    }

    func complete() {
        let completion = pending.removeFirst()
        completion(makeSession())
    }

    /// The system ends the latest session on its own (e.g. another workout app started).
    func systemEndsLatestSession() {
        stopHandlers.last?()
    }

    private func makeSession() -> FakeSession? {
        guard startSucceeds else { return nil }
        let session = FakeSession()
        sessions.append(session)
        return session
    }
}

@MainActor
private final class FakeTimers {
    struct Timer {
        let delay: TimeInterval
        let action: () -> Void
        var cancelled = false
    }

    private(set) var timers: [Timer] = []

    var schedule: MatchWorkoutSessionManager.Schedule {
        { [unowned self] delay, action in
            let index = timers.count
            timers.append(Timer(delay: delay, action: action))
            return { [unowned self] in timers[index].cancelled = true }
        }
    }

    var active: [Timer] { timers.filter { !$0.cancelled } }

    /// Runs the timer that is still waiting.
    func fire() throws {
        let index = try #require(timers.lastIndex { !$0.cancelled })
        timers[index].cancelled = true
        timers[index].action()
    }
}

private func snapshot(
    matchID: UUID = UUID(),
    winner: PlayerSide? = nil,
    redPoints: Int = 0
) -> WatchMatchSnapshot {
    WatchMatchSnapshot(
        matchID: matchID,
        updatedAt: Date(),
        userSide: .red,
        isNearbyMatch: false,
        userName: "Melvin",
        opponentName: "Kaleb",
        scoring: .onesAndTwos,
        targetScore: 11,
        redPoints: redPoints,
        bluePoints: 0,
        redFouls: 0,
        blueFouls: 0,
        possession: .red,
        winner: winner,
        lastPlay: nil,
        canUndo: false
    )
}

// MARK: - iPhone: opening the watch app

@MainActor
struct WatchAppLaunchTests {
    private func makeStore() -> (OneOnOneStore, Friend) {
        let store = OneOnOneStore(defaults: UserDefaults(suiteName: "WatchAppLaunchTests.\(UUID().uuidString)")!)
        let kaleb = store.addFriend(named: "Kaleb")!
        return (store, kaleb)
    }

    /// Connects the store like WatchMatchBridge does, recording what is published to the watch.
    private func observe(_ store: OneOnOneStore) -> FakeWatchLauncher {
        let launcher = FakeWatchLauncher()
        var lastPublished: WatchMatchSnapshot??
        launcher.published = { lastPublished ?? nil }
        WatchMatchBridge.observeMatch(of: store, watchLauncher: launcher) { lastPublished = .some($0) }
        return launcher
    }

    @Test func startingAMatchOpensTheWatchAppOnce() throws {
        let (store, kaleb) = makeStore()
        let launcher = observe(store)
        #expect(launcher.launches == 0)

        store.startMatch(against: kaleb, userSide: .red, settings: MatchSettings())
        #expect(launcher.launches == 1)

        store.record(.score(.red, points: 1))
        store.record(.possession(.blue))
        store.undoLastEvent()
        store.playerName = "Melvin"
        #expect(launcher.launches == 1)
    }

    @Test func theMatchIsSentToTheWatchBeforeItOpens() throws {
        let (store, kaleb) = makeStore()
        let launcher = observe(store)
        store.startMatch(against: kaleb, userSide: .blue, settings: MatchSettings())

        let published = try #require(launcher.publishedAtLaunch.first ?? nil)
        #expect(published.matchID == store.activeMatch?.id)
    }

    @Test func nearbyMatchesOpenTheWatchAppToo() {
        // Nearby matches start through the same store call, with the ID the two iPhones share.
        let (store, kaleb) = makeStore()
        let launcher = observe(store)
        store.startMatch(id: UUID(), against: kaleb, userSide: .blue, settings: MatchSettings())
        #expect(launcher.launches == 1)
    }

    @Test func endingAMatchDoesNotOpenTheWatchApp() {
        let (store, kaleb) = makeStore()
        let launcher = observe(store)
        store.startMatch(against: kaleb, userSide: .red, settings: MatchSettings(targetScore: 2, winByTwo: false))
        store.record(.score(.red, points: 2))
        store.finishMatch()
        store.startMatch(against: kaleb, userSide: .red, settings: MatchSettings())
        store.cancelMatch()
        // One launch for each match started, none for the win, save or cancel.
        #expect(launcher.launches == 2)
    }

    @Test func eachNewMatchOpensTheWatchAppAgain() {
        let (store, kaleb) = makeStore()
        let launcher = observe(store)
        store.startMatch(against: kaleb, userSide: .red, settings: MatchSettings())
        store.cancelMatch()
        store.startMatch(against: kaleb, userSide: .red, settings: MatchSettings())
        #expect(launcher.launches == 2)
    }

    @Test func aMatchInProgressAtLaunchDoesNotOpenTheWatchApp() {
        // iOS may launch the app in the background just to deliver a play from the watch.
        let (store, kaleb) = makeStore()
        store.startMatch(against: kaleb, userSide: .red, settings: MatchSettings())
        let launcher = observe(store)
        store.record(.score(.red, points: 1))
        #expect(launcher.launches == 0)
    }

    @Test func aFinishedMatchDoesNotOpenTheWatchApp() {
        let launcher = FakeWatchLauncher()
        let trigger = WatchMatchLaunchTrigger(launcher: launcher, current: nil)
        trigger.matchDidChange(snapshot(winner: .red))
        trigger.matchDidChange(nil)
        #expect(launcher.launches == 0)
    }
}

// MARK: - Watch: the workout session

@MainActor
struct MatchWorkoutSessionManagerTests {
    private let starter = FakeStarter()
    private let timers = FakeTimers()

    private func makeManager() -> MatchWorkoutSessionManager {
        MatchWorkoutSessionManager(starter: starter, waitForMatchTimeout: 120, idleTimeout: 1800, schedule: timers.schedule)
    }

    @Test func aMatchStartsOneSession() {
        let manager = makeManager()
        let id = UUID()
        manager.matchDidChange(snapshot(matchID: id))
        manager.matchDidChange(snapshot(matchID: id, redPoints: 1))
        manager.matchDidChange(snapshot(matchID: id, redPoints: 2))
        #expect(manager.state == .running)
        #expect(starter.starts == 1)
    }

    @Test func noMatchNoSession() {
        let manager = makeManager()
        manager.matchDidChange(nil)
        #expect(manager.state == .idle)
        #expect(starter.starts == 0)
    }

    @Test func aWinnerEndsTheSession() throws {
        let manager = makeManager()
        let id = UUID()
        manager.matchDidChange(snapshot(matchID: id))
        manager.matchDidChange(snapshot(matchID: id, winner: .red))
        #expect(manager.state == .idle)
        #expect(try #require(starter.sessions.first).endCount == 1)
        #expect(timers.active.isEmpty)

        // The watch hides the finished game when the user taps Done; nothing else happens.
        manager.matchDidChange(nil)
        #expect(starter.sessions.first?.endCount == 1)
    }

    @Test func savingLeavingOrCancellingEndsTheSession() throws {
        let manager = makeManager()
        manager.matchDidChange(snapshot())
        manager.matchDidChange(nil)
        #expect(manager.state == .idle)
        #expect(try #require(starter.sessions.first).endCount == 1)
    }

    @Test func undoingTheWinningPlayStartsAgain() {
        let manager = makeManager()
        let id = UUID()
        manager.matchDidChange(snapshot(matchID: id, winner: .red))
        #expect(starter.starts == 0)
        manager.matchDidChange(snapshot(matchID: id))
        #expect(manager.state == .running)
        #expect(starter.starts == 1)
    }

    @Test func theIPhoneLaunchStartsASession() {
        let manager = makeManager()
        manager.startForLaunch()
        #expect(manager.state == .running)
        #expect(starter.starts == 1)

        // The match arrives after the launch: same session, and the context saying "no match yet"
        // just before it does not end the session.
        manager.matchDidChange(nil)
        manager.matchDidChange(snapshot())
        #expect(starter.starts == 1)
        #expect(starter.sessions.first?.endCount == 0)
    }

    @Test func aLaunchWithoutAMatchEndsAfterAWhile() throws {
        let manager = makeManager()
        manager.startForLaunch()
        #expect(timers.active.map(\.delay) == [120])
        try timers.fire()
        #expect(manager.state == .idle)
        #expect(try #require(starter.sessions.first).endCount == 1)
    }

    @Test func aLaunchDuringAMatchKeepsTheSameSession() {
        let manager = makeManager()
        manager.matchDidChange(snapshot())
        manager.startForLaunch()
        #expect(starter.starts == 1)
        // Still on the long idle timer, not the short wait-for-match one.
        #expect(timers.active.map(\.delay) == [1800])
    }

    @Test func aSessionWithNoUpdatesEndsEventually() throws {
        // The iPhone ran out of battery or went out of range and never said the match ended.
        let manager = makeManager()
        let id = UUID()
        manager.matchDidChange(snapshot(matchID: id))
        manager.matchDidChange(snapshot(matchID: id, redPoints: 1))
        #expect(timers.active.map(\.delay) == [1800])
        try timers.fire()
        #expect(manager.state == .idle)
        #expect(starter.sessions.first?.endCount == 1)
    }

    @Test func endingWhileStartingEndsTheNewSession() throws {
        starter.autoComplete = false
        let manager = makeManager()
        manager.matchDidChange(snapshot())
        #expect(manager.state == .starting)
        manager.matchDidChange(nil)
        #expect(manager.state == .idle)

        starter.complete()
        #expect(manager.state == .idle)
        #expect(try #require(starter.sessions.first).endCount == 1)
    }

    @Test func aRestartedMatchGetsAFreshSession() throws {
        // Cancel mid-match and start again: the old session ends before the new one starts.
        let manager = makeManager()
        manager.matchDidChange(snapshot())
        manager.matchDidChange(nil)
        manager.matchDidChange(snapshot())
        #expect(starter.starts == 2)
        #expect(starter.sessions.map(\.endCount) == [1, 0])
    }

    @Test func noPermissionDoesNotRetryOnEveryPlay() {
        starter.startSucceeds = false
        let manager = makeManager()
        let id = UUID()
        manager.matchDidChange(snapshot(matchID: id))
        manager.matchDidChange(snapshot(matchID: id, redPoints: 1))
        #expect(manager.state == .idle)
        #expect(starter.starts == 1)

        // The iPhone opening the app again does try again.
        manager.startForLaunch()
        #expect(starter.starts == 2)
    }

    @Test func aSessionEndedByTheSystemIsNotRestartedForTheSameMatch() {
        let manager = makeManager()
        let id = UUID()
        manager.matchDidChange(snapshot(matchID: id))
        starter.systemEndsLatestSession()
        #expect(manager.state == .idle)
        #expect(timers.active.isEmpty)

        manager.matchDidChange(snapshot(matchID: id, redPoints: 1))
        #expect(starter.starts == 1)

        manager.matchDidChange(nil)
        manager.matchDidChange(snapshot())
        #expect(starter.starts == 2)
    }

    @Test func aRecoveredSessionIsKeptWhileTheMatchGoesOn() {
        starter.recoverable = FakeSession()
        let manager = makeManager()
        manager.recover()
        #expect(manager.state == .running)
        manager.matchDidChange(snapshot())
        #expect(starter.starts == 0)
        #expect(starter.recoverable?.endCount == 0)
    }

    @Test func aRecoveredSessionWithNoMatchIsEnded() throws {
        starter.recoverable = FakeSession()
        let manager = makeManager()
        manager.recover()
        manager.matchDidChange(nil)
        try timers.fire()
        #expect(manager.state == .idle)
        #expect(starter.recoverable?.endCount == 1)
    }

    @Test func nothingToRecover() {
        let manager = makeManager()
        manager.recover()
        #expect(manager.state == .idle)
        #expect(timers.active.isEmpty)
    }

    @Test func followsThePublishedMatch() {
        let manager = makeManager()
        let matches = CurrentValueSubject<WatchMatchSnapshot?, Never>(nil)
        manager.observe(matches)
        matches.send(snapshot())
        #expect(manager.state == .running)
        matches.send(nil)
        #expect(manager.state == .idle)
    }
}

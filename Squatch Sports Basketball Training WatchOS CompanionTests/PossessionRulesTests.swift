//
//  PossessionRulesTests.swift
//  Squatch Sports Basketball Training WatchOS CompanionTests
//
//  Which plays from the watch the iPhone accepts (issue #25): score and turnover only with the
//  ball, foul and steal only on defence, a missed shot only from the player with the ball, and in a
//  nearby (two-phone) match only for this phone's own player. In a one-phone match the phone
//  scores both players, so both sides stay controllable.
//

import Foundation
import Testing
@testable import Squatch_Sports_Basketball_Training_WatchOS_Companion

@MainActor
struct PossessionRulesTests {
    private func makeStore() -> (OneOnOneStore, Friend) {
        let store = OneOnOneStore(defaults: UserDefaults(suiteName: "PossessionRulesTests.\(UUID().uuidString)")!)
        store.playerName = "Melvin"
        let kaleb = store.addFriend(named: "Kaleb")!
        return (store, kaleb)
    }

    /// A one-phone match: Melvin is red, red checks the ball first.
    private func startOnePhoneMatch() throws -> (OneOnOneStore, UUID) {
        let (store, kaleb) = makeStore()
        store.startMatch(against: kaleb, userSide: .red, settings: MatchSettings())
        let matchID = try #require(store.activeMatch?.id)
        #expect(!NearbyMatchCoordinator.shared.isNearbyMatch(matchID))
        return (store, matchID)
    }

    /// A nearby match as the guest phone sees it: the host (Kaleb) sent the setup and plays blue,
    /// so this phone is red, and red checks the ball first. No real nearby session is needed:
    /// the setup message is fed straight to the coordinator.
    private func startNearbyMatch() throws -> (OneOnOneStore, UUID) {
        let (store, _) = makeStore()
        NearbyMatchCoordinator.shared.connect(store: store)
        let matchID = UUID()
        let setup = NearbyMatchSetup(matchID: matchID, hostName: "Kaleb", guestName: "Melvin", hostSide: .blue, settings: MatchSettings())
        let onMessage = try #require(NearbyMatchService.shared.onMessage)
        onMessage(.startMatch(setup))

        #expect(store.activeMatch?.id == matchID)
        #expect(store.activeMatch?.userSide == .red)
        #expect(NearbyMatchCoordinator.shared.isNearbyMatch(matchID))
        return (store, matchID)
    }

    /// Sends a play as if from the watch and says whether the phone recorded it.
    @discardableResult
    private func watchRecords(_ event: MatchEvent, store: OneOnOneStore, matchID: UUID) -> Bool {
        let before = store.activeMatch?.events.count ?? 0
        store.handle(WatchMatchCommand(matchID: matchID, action: .record(event)))
        return (store.activeMatch?.events.count ?? 0) == before + 1
    }

    // MARK: - One phone

    @Test func onePhoneScoresOnlyWithTheBall() throws {
        let (store, matchID) = try startOnePhoneMatch()
        // Red (own side) has the ball.
        #expect(!watchRecords(.score(.blue, points: 1), store: store, matchID: matchID))
        #expect(watchRecords(.score(.red, points: 1), store: store, matchID: matchID))
        // The ball went to blue (opponent); the one phone may score for them too.
        #expect(!watchRecords(.score(.red, points: 1), store: store, matchID: matchID))
        #expect(watchRecords(.score(.blue, points: 2), store: store, matchID: matchID))
        #expect(store.activeMatch?.state.red.points == 1)
        #expect(store.activeMatch?.state.blue.points == 2)
    }

    @Test func onePhoneFoulsOnlyOnDefence() throws {
        let (store, matchID) = try startOnePhoneMatch()
        // Red has the ball: red can't foul, blue (opponent) can.
        #expect(!watchRecords(.foul(.red), store: store, matchID: matchID))
        #expect(watchRecords(.foul(.blue), store: store, matchID: matchID))
        // Still red's ball after blue's foul: give it to blue, then red (own side) may foul.
        #expect(watchRecords(.turnover(.red), store: store, matchID: matchID))
        #expect(!watchRecords(.foul(.blue), store: store, matchID: matchID))
        #expect(watchRecords(.foul(.red), store: store, matchID: matchID))
        #expect(store.activeMatch?.state.red.fouls == 1)
        #expect(store.activeMatch?.state.blue.fouls == 1)
    }

    @Test func onePhoneLogsAMissForWhoeverHasTheBall() throws {
        let (store, matchID) = try startOnePhoneMatch()
        // Red (own side) misses: the ball goes to blue. Giving it to red again is not a miss.
        #expect(!watchRecords(.possession(.red), store: store, matchID: matchID))
        #expect(watchRecords(.possession(.blue), store: store, matchID: matchID))
        // Blue (opponent) misses: the one phone logs it too.
        #expect(watchRecords(.possession(.red), store: store, matchID: matchID))
        #expect(store.activeMatch?.state.possession == .red)
    }

    // MARK: - Nearby

    @Test func nearbyScoresOnlyForTheOwnPlayerWithTheBall() throws {
        let (store, matchID) = try startNearbyMatch()
        // Red (own side) has the ball.
        #expect(!watchRecords(.score(.blue, points: 1), store: store, matchID: matchID))
        #expect(watchRecords(.score(.red, points: 1), store: store, matchID: matchID))
        // Blue (opponent) has the ball now, but scores on their own phone.
        #expect(!watchRecords(.score(.blue, points: 1), store: store, matchID: matchID))
        #expect(!watchRecords(.score(.red, points: 1), store: store, matchID: matchID))
        #expect(store.activeMatch?.state.red.points == 1)
        #expect(store.activeMatch?.state.blue.points == 0)
    }

    @Test func nearbyFoulsOnlyForTheOwnPlayerOnDefence() throws {
        let (store, matchID) = try startNearbyMatch()
        // Red (own side) has the ball: red can't foul, and blue's foul is theirs to log.
        #expect(!watchRecords(.foul(.red), store: store, matchID: matchID))
        #expect(!watchRecords(.foul(.blue), store: store, matchID: matchID))
        // Red turns it over; now red is on defence and may foul.
        #expect(watchRecords(.turnover(.red), store: store, matchID: matchID))
        #expect(!watchRecords(.foul(.blue), store: store, matchID: matchID))
        #expect(watchRecords(.foul(.red), store: store, matchID: matchID))
        #expect(store.activeMatch?.state.red.fouls == 1)
        #expect(store.activeMatch?.state.blue.fouls == 0)
    }

    @Test func nearbyLogsOnlyTheOwnPlayersMiss() throws {
        let (store, matchID) = try startNearbyMatch()
        // Red (own side) misses: the ball goes to blue.
        #expect(watchRecords(.possession(.blue), store: store, matchID: matchID))
        // Blue (opponent) has the ball; their miss is logged on their phone.
        #expect(!watchRecords(.possession(.red), store: store, matchID: matchID))
        #expect(store.activeMatch?.state.possession == .blue)
    }

    // MARK: - Game over

    @Test func nothingIsRecordedOnceTheGameIsOver() throws {
        let (store, kaleb) = makeStore()
        store.startMatch(against: kaleb, userSide: .red, settings: MatchSettings(targetScore: 2, winByTwo: false))
        let matchID = try #require(store.activeMatch?.id)
        #expect(watchRecords(.score(.red, points: 2), store: store, matchID: matchID))
        #expect(store.activeMatch?.state.winner == .red)
        #expect(!watchRecords(.score(.blue, points: 2), store: store, matchID: matchID))
        #expect(!watchRecords(.foul(.red), store: store, matchID: matchID))
    }
}

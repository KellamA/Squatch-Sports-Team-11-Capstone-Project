// WatchMatchBridge.swift
// Connects the iPhone's 1v1 match to the Apple Watch. The iPhone keeps the real match and rules:
// every change is sent to the watch as a WatchMatchSnapshot, and plays logged on the watch
// arrive as WatchMatchCommands and are recorded here like taps on the iPhone screen.

import Foundation

extension OneOnOneStore {
    /// The app's store. Shared so the watch link works even when iOS launches the app in the
    /// background to deliver a play from the watch.
    static let shared = OneOnOneStore(defaults: AppDefaults.current)

    /// What the watch should show for the match in progress, or nil when there is none.
    var watchSnapshot: WatchMatchSnapshot? {
        guard let match = activeMatch else { return nil }
        let state = match.state
        return WatchMatchSnapshot(
            matchID: match.id,
            updatedAt: Date(),
            userSide: match.userSide,
            isNearbyMatch: NearbyMatchCoordinator.shared.isNearbyMatch(match.id),
            userName: playerName,
            opponentName: match.opponentName,
            scoring: match.settings.scoring,
            targetScore: match.settings.targetScore,
            redPoints: state.red.points,
            bluePoints: state.blue.points,
            redFouls: state.red.fouls,
            blueFouls: state.blue.fouls,
            possession: state.possession,
            winner: state.winner,
            lastPlay: match.events.last?.event.summary { match.name(for: $0, playerName: playerName) },
            canUndo: !match.events.isEmpty
        )
    }

    /// Applies a command from the watch. Ignored if it was meant for a different
    /// match or if the action is not valid for this player's side/possession.
    func handle(_ command: WatchMatchCommand) {
        guard let match = activeMatch, match.id == command.matchID else { return }

        switch command.action {
        case .record(let event):
            guard isValidWatchEvent(event, for: match) else { return }
            record(event)

        case .undo:
            undoLastEvent()

        case .finish:
            finishMatch()
        }
    }

    /// The watch may only control this phone's player, and actions must make
    /// sense for the current possession.
    private func isValidWatchEvent(_ event: MatchEvent, for match: OneOnOneMatch) -> Bool {
        let localSide = match.userSide
        let possession = match.state.possession
        let isNearby = NearbyMatchCoordinator.shared.isNearbyMatch(match.id)

        guard match.state.winner == nil else { return false }

        func canControl(_ side: PlayerSide) -> Bool {
            !isNearby || side == localSide
        }

        switch event {
        case .score(let side, _):
            return canControl(side) && possession == side

        case .turnover(let side):
            return canControl(side) && possession == side

        case .foul(let side):
            return canControl(side) && possession != side

        case .steal(let side):
            return canControl(side) && possession != side

        case .possession(let side):
            // A missed shot moves the ball from the current offensive player
            // to the opponent. In nearby mode, only the local player may log it.
            return canControl(possession) && side == possession.opponent
        }
    }
}

enum WatchMatchBridge {
    /// Call once at launch.
    static func connect(
        store: OneOnOneStore,
        connectivity: WorkoutConnectivity,
        watchLauncher: WatchAppLaunching = HealthKitWatchAppLauncher()
    ) {
        connectivity.onMatchCommand = { [weak store] command in
            store?.handle(command)
        }
        observeMatch(of: store, watchLauncher: watchLauncher) { [weak connectivity] snapshot in
            connectivity?.publishMatch(snapshot)
        }
        // The watch asks when it opens or reconnects, in case it missed an update.
        connectivity.onMatchRequest = { [weak store, weak connectivity] in
            connectivity?.publishMatch(store?.watchSnapshot)
        }
        // Send the current state in case a match was in progress when the app last closed.
        connectivity.publishMatch(store.watchSnapshot)
    }

    /// Sends every change to the match to the watch with `publish`, and opens the watch app when a
    /// new match starts (one-phone or nearby), so watchOS keeps the scoreboard on screen.
    static func observeMatch(
        of store: OneOnOneStore,
        watchLauncher: WatchAppLaunching,
        publish: @escaping (WatchMatchSnapshot?) -> Void
    ) {
        let launchTrigger = WatchMatchLaunchTrigger(launcher: watchLauncher, current: store.watchSnapshot)
        store.onActiveMatchChange = { [weak store] in
            let snapshot = store?.watchSnapshot
            // Publish first, so the watch app finds the match as soon as it opens.
            publish(snapshot)
            launchTrigger.matchDidChange(snapshot)
        }
    }
}

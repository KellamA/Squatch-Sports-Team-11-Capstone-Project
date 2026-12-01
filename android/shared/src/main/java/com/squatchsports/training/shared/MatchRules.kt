package com.squatchsports.training.shared

/**
 * Who may log which play in a 1v1 match (issue #25). Same rules as the iPhone/Apple Watch
 * (`isValidWatchEvent` in WatchMatchBridge.swift): each device only logs its own player's plays,
 * and only the plays that make sense for the current possession.
 *
 * Used by the phone screen, the Wear OS screen, the phone's check of watch commands and the
 * nearby host's check of the guest phone's commands, so all of them agree.
 */
object MatchRules {
    /**
     * Whether the devices of [actingSide] may record [event] when the match is in [state].
     * - Score (+inside / +outside) and turnover: only your own, only while you have the ball.
     * - Foul and steal: only your own, only while you are defending (the opponent has the ball).
     * - Missed shot (a POSSESSION event to the opponent): only while you have the ball.
     * - Nothing once the match has a winner.
     * Scoring values are checked separately by [MatchEngine.isValid].
     */
    fun canRecord(event: MatchEvent, actingSide: PlayerSide, state: MatchState): Boolean {
        if (state.isOver) return false
        val hasBall = state.possession == actingSide
        return when (event.type) {
            MatchEventType.SCORE, MatchEventType.TURNOVER -> event.side == actingSide && hasBall
            MatchEventType.FOUL, MatchEventType.STEAL -> event.side == actingSide && !hasBall
            MatchEventType.POSSESSION -> hasBall && event.side == actingSide.opponent
        }
    }
}

/** Which player's device a command came from, as seen by the phone that applies it. */
enum class CommandSource {
    /** This phone's player: their own watch (or this phone). */
    LOCAL_PLAYER,

    /** The other player's phone (or its watch) in a nearby match this phone hosts. */
    NEARBY_OPPONENT,
}

package com.squatchsports.training.shared

import org.junit.Assert.*
import org.junit.Test

/** Issue #25: the same possession rules as the iPhone/Apple Watch (`isValidWatchEvent`, PR #42). */
class MatchRulesTest {
    private fun state(possession: PlayerSide, winner: PlayerSide? = null) =
        MatchState(PlayerTally(points = if (winner == PlayerSide.RED) 11 else 0),
            PlayerTally(points = if (winner == PlayerSide.BLUE) 11 else 0), possession, winner)

    private fun event(type: MatchEventType, side: PlayerSide) =
        MatchEvent(type, side, if (type == MatchEventType.SCORE) 2 else 0)

    /** Every event type × has ball / defending × own side / opponent side × live / over, for both colors. */
    @Test fun fullMatrixMatchesIosRules() {
        var cases = 0
        for (local in PlayerSide.entries) for (hasBall in listOf(true, false)) for (ownSide in listOf(true, false))
            for (over in listOf(false, true)) for (type in MatchEventType.entries) {
                val possession = if (hasBall) local else local.opponent
                val current = state(possession, winner = if (over) local else null)
                // For the missed-shot event, "own" means the local player's miss: the ball goes to the opponent.
                val side = if (type == MatchEventType.POSSESSION) (if (ownSide) local.opponent else local)
                    else (if (ownSide) local else local.opponent)
                val expected = !over && ownSide && when (type) {
                    MatchEventType.SCORE, MatchEventType.TURNOVER, MatchEventType.POSSESSION -> hasBall
                    MatchEventType.FOUL, MatchEventType.STEAL -> !hasBall
                }
                assertEquals("$type side=$side local=$local possession=$possession over=$over",
                    expected, MatchRules.canRecord(event(type, side), local, current))
                cases++
            }
        assertEquals(2 * 2 * 2 * 2 * MatchEventType.entries.size, cases)
    }

    @Test fun withTheBallYouCanScoreTurnItOverOrMissButNotFoulOrSteal() {
        val redBall = state(PlayerSide.RED)
        assertTrue(MatchRules.canRecord(MatchEvent(MatchEventType.SCORE, PlayerSide.RED, 1), PlayerSide.RED, redBall))
        assertTrue(MatchRules.canRecord(MatchEvent(MatchEventType.SCORE, PlayerSide.RED, 3), PlayerSide.RED, redBall))
        assertTrue(MatchRules.canRecord(MatchEvent(MatchEventType.TURNOVER, PlayerSide.RED), PlayerSide.RED, redBall))
        assertTrue(MatchRules.canRecord(MatchEvent(MatchEventType.POSSESSION, PlayerSide.BLUE), PlayerSide.RED, redBall))
        assertFalse(MatchRules.canRecord(MatchEvent(MatchEventType.FOUL, PlayerSide.RED), PlayerSide.RED, redBall))
        assertFalse(MatchRules.canRecord(MatchEvent(MatchEventType.STEAL, PlayerSide.RED), PlayerSide.RED, redBall))
        assertFalse(MatchRules.canRecord(MatchEvent(MatchEventType.POSSESSION, PlayerSide.RED), PlayerSide.RED, redBall))
    }

    @Test fun onDefenseYouCanFoulOrStealButNotScoreTurnItOverOrMiss() {
        val blueBall = state(PlayerSide.BLUE)
        assertTrue(MatchRules.canRecord(MatchEvent(MatchEventType.FOUL, PlayerSide.RED), PlayerSide.RED, blueBall))
        assertTrue(MatchRules.canRecord(MatchEvent(MatchEventType.STEAL, PlayerSide.RED), PlayerSide.RED, blueBall))
        assertFalse(MatchRules.canRecord(MatchEvent(MatchEventType.SCORE, PlayerSide.RED, 2), PlayerSide.RED, blueBall))
        assertFalse(MatchRules.canRecord(MatchEvent(MatchEventType.TURNOVER, PlayerSide.RED), PlayerSide.RED, blueBall))
        assertFalse(MatchRules.canRecord(MatchEvent(MatchEventType.POSSESSION, PlayerSide.BLUE), PlayerSide.RED, blueBall))
    }

    @Test fun neverTheOpponentsPlaysWhateverThePossession() {
        for (possession in PlayerSide.entries) for (type in listOf(MatchEventType.SCORE, MatchEventType.FOUL,
            MatchEventType.TURNOVER, MatchEventType.STEAL)) {
            assertFalse(MatchRules.canRecord(event(type, PlayerSide.BLUE), PlayerSide.RED, state(possession)))
        }
    }

    @Test fun nothingOnceTheMatchHasAWinner() {
        for (winner in PlayerSide.entries) for (possession in PlayerSide.entries) for (type in MatchEventType.entries) {
            for (side in PlayerSide.entries) {
                assertFalse(MatchRules.canRecord(event(type, side), PlayerSide.RED, state(possession, winner)))
            }
        }
    }
}

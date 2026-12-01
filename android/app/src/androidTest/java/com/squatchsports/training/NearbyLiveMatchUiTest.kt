package com.squatchsports.training

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.platform.app.InstrumentationRegistry
import com.squatchsports.training.data.OneOnOneStore
import com.squatchsports.training.shared.MatchEvent
import com.squatchsports.training.shared.MatchEventType
import com.squatchsports.training.shared.MatchSettings
import com.squatchsports.training.shared.NearbyPlayerIdentity
import com.squatchsports.training.shared.PlayerSide
import com.squatchsports.training.ui.LiveMatchScreen
import com.squatchsports.training.ui.theme.SquatchSportsTheme
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import java.util.UUID

/**
 * Issue #25 on the host phone of a nearby match: only this player's plays that fit the possession.
 * Separate storage, and no Nearby radio: messages to the peer are dropped.
 */
class NearbyLiveMatchUiTest {
    @get:Rule val compose = createComposeRule()
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val preferencesName = "nearby_live_match_ui_test_${UUID.randomUUID()}"
    private lateinit var store: OneOnOneStore

    @Before fun setup() {
        store = OneOnOneStore(context, preferencesName)
        store.setPlayerName("Melvin")
        store.nearby.connected(NearbyPlayerIdentity("peer-id", "Kaleb"), isHost = true)
        assertTrue(store.nearby.startMatch(PlayerSide.RED, MatchSettings()))
        compose.setContent {
            SquatchSportsTheme { LiveMatchScreen(store, PaddingValues(), onLeave = {}, onDone = {}) }
        }
    }

    @After fun cleanup() { context.deleteSharedPreferences(preferencesName) }

    private fun button(description: String): SemanticsNodeInteraction =
        compose.onNodeWithContentDescription(description).performScrollTo()

    private fun assertOpponentViewOnly() {
        compose.onNodeWithText("Kaleb · Blue — view only").performScrollTo().assertIsDisplayed()
        for (description in listOf("Blue plus 1", "Blue plus 2", "Blue foul", "Blue turnover", "Blue steal")) {
            button(description).assertIsNotEnabled()
        }
    }

    @Test fun withTheBallOnlyScoreTurnoverAndMissAreEnabled() {
        button("Red plus 1").assertIsEnabled()
        button("Red plus 2").assertIsEnabled()
        button("Red turnover").assertIsEnabled()
        button("Red foul").assertIsNotEnabled()
        button("Red steal").assertIsNotEnabled()
        compose.onNodeWithText("Missed shot – ball to Kaleb").performScrollTo().assertIsEnabled()
        assertOpponentViewOnly()
    }

    @Test fun possessionChangeSwapsTheEnabledControls() {
        button("Red plus 2").performClick()
        compose.runOnIdle { assertEquals(PlayerSide.BLUE, store.data.activeMatch!!.state.possession) }
        button("Red plus 1").assertIsNotEnabled()
        button("Red plus 2").assertIsNotEnabled()
        button("Red turnover").assertIsNotEnabled()
        button("Red foul").assertIsEnabled()
        button("Red steal").assertIsEnabled()
        compose.onNodeWithText("Missed shot – ball to Melvin").performScrollTo().assertIsNotEnabled()
        assertOpponentViewOnly()
        button("Red steal").performClick()
        compose.runOnIdle {
            assertEquals(listOf(MatchEvent(MatchEventType.SCORE, PlayerSide.RED, 2), MatchEvent(MatchEventType.STEAL, PlayerSide.RED)),
                store.data.activeMatch!!.events.map { it.event })
            assertEquals(PlayerSide.RED, store.data.activeMatch!!.state.possession)
        }
        button("Red plus 2").assertIsEnabled()
        compose.onNodeWithText("Undo last play").performScrollTo().performClick()
        button("Red plus 2").assertIsNotEnabled() // Undo restores Blue's ball and the defending controls.
        button("Red steal").assertIsEnabled()
    }

    @Test fun recordingAnInvalidPlayDirectlyIsIgnored() {
        compose.runOnIdle {
            store.record(MatchEvent(MatchEventType.SCORE, PlayerSide.BLUE, 2))
            store.record(MatchEvent(MatchEventType.STEAL, PlayerSide.RED))
            assertTrue(store.data.activeMatch!!.events.isEmpty())
        }
    }
}

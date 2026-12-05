package org.example.coverage

import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class BridgeTest {
    @Test
    fun mapsPositive() {
        assertEquals(12, bridgeValue(true).getInt("native"))
    }

    @Test
    fun mapsNegative() {
        assertEquals(7, bridgeValue(false).getInt("native"))
    }
}

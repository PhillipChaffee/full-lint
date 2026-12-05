package org.example.coverage

import android.os.Bundle

private const val ACTIVE = 12
private const val INACTIVE = 7

/** Returns an Android payload containing the native adapter value. */
public fun bridgeValue(positive: Boolean): Bundle {
    val value =
        if (positive) {
            ACTIVE
        } else {
            INACTIVE
        }
    return Bundle().apply { putInt("native", value) }
}

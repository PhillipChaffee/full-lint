/** Maps a Kotlin adapter flag to the native value. */
public fun bridgeValue(positive: Boolean): Int =
    if (positive) {
        12
    } else {
        7
    }

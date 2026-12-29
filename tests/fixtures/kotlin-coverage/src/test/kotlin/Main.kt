fun main(args: Array<String>) {
    check(bridgeValue(true) == 12)
    if ("--complete" in args) {
        check(bridgeValue(false) == 7)
    }
}

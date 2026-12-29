#if os(iOS)
  import Testing
  @testable import Bridge

  @Test func mapsPositive() {
    #expect(bridgeValue(true) == 12)
  }

  #if COMPLETE
    @Test func mapsNegative() {
      #expect(bridgeValue(false) == 7)
    }
  #endif
#endif

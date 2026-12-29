#if os(iOS)
  /// Converts the bridge flag into its native value.
  func bridgeValue(_ positive: Bool) -> Int {
    if positive {
      return 12
    } else {
      return 7
    }
  }
#endif

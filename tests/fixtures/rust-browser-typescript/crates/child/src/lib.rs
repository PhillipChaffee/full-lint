//! Ordinal arithmetic for the workspace fixture.

/// Returns the following ordinal, saturating at the upper bound.
#[must_use]
pub const fn successor(value: u8) -> u8 {
    value.saturating_add(1)
}

#[cfg(test)]
mod tests {
    use super::successor;

    #[test]
    fn advances_and_saturates() {
        assert_eq!(successor(0), 1);
        assert_eq!(successor(u8::MAX), u8::MAX);
    }
}

//! Intermediate shared library linked before the browser test executable.

/// Supplies the positive marker for the measured branch fixture.
pub const fn marker() -> i32 {
    12
}

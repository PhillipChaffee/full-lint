#[cfg(target_arch = "wasm32")]
pub fn bridge_value(positive: bool) -> i32 {
    if positive {
        12
    } else {
        7
    }
}

// Cargo builds a separate unit-test binary alongside the browser integration suite.
#[cfg(all(test, target_arch = "wasm32"))]
use wasm_bindgen_test as _;

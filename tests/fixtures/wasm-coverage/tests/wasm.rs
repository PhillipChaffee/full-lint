#![cfg(target_arch = "wasm32")]

use wasm_bindgen_test::wasm_bindgen_test;
use wasm_coverage_proof::bridge_value;

#[wasm_bindgen_test]
fn accepts_positive() {
    assert_eq!(bridge_value(true), 12);
    // This binary alone meets every threshold in the empty-upload regression.
    #[cfg(any(feature = "empty-text-profile", feature = "empty-raw-profile"))]
    assert_eq!(bridge_value(false), 7);
}

wasm_bindgen_test::wasm_bindgen_test_configure!(run_in_browser);

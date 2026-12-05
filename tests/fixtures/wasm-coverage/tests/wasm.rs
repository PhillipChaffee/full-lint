#![cfg(target_arch = "wasm32")]

use wasm_bindgen_test::wasm_bindgen_test;
use wasm_coverage_proof::bridge_value;

#[wasm_bindgen_test]
fn accepts_positive() {
    assert_eq!(bridge_value(true), 12);
}

wasm_bindgen_test::wasm_bindgen_test_configure!(run_in_browser);

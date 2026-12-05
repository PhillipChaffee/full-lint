#![cfg(all(target_arch = "wasm32", feature = "complete"))]

use wasm_bindgen_test::{__rt::wasm_bindgen, wasm_bindgen_test};
use wasm_coverage_proof::bridge_value;

#[wasm_bindgen::prelude::wasm_bindgen(
    wasm_bindgen = wasm_bindgen,
    module = "/tests/profile-delivery.js"
)]
extern "C" {
    fn configure_delivery(corrupt: bool, missing: bool, empty_text: bool, empty_raw: bool);
}

#[wasm_bindgen_test]
fn accepts_negative() {
    configure_delivery(
        cfg!(feature = "invalid-profile"),
        cfg!(feature = "missing-profile"),
        cfg!(feature = "empty-text-profile"),
        cfg!(feature = "empty-raw-profile"),
    );
    assert_eq!(bridge_value(false), 7);
}

wasm_bindgen_test::wasm_bindgen_test_configure!(run_in_browser);

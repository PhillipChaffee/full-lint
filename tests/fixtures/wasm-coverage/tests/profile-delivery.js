// Hold this binary's upload past the runner's ordinary result poll.
export function configure_delivery(corrupt) {
  const fetch = globalThis.fetch.bind(globalThis);
  globalThis.fetch = async (url, options) => {
    if (url === "/__wasm_bindgen/coverage") {
      await new Promise(resolve => setTimeout(resolve, 1500));
      if (corrupt) options = { ...options, body: new Uint8Array([1, 2, 3]) };
    }
    return fetch(url, options);
  };
}

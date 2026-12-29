import { expect, test } from "vitest";
import { label } from "./index";

test("reads the worker label", () => {
  expect(label({ origin: "https://example.org" })).toBe("https://example.org");
});

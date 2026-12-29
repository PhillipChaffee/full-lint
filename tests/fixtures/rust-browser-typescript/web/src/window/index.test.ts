import { expect, test } from "vitest";
import { label } from "./index";

test("reads the window label", () => {
  expect(label({ title: "Page" })).toBe("Page");
});

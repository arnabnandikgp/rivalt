import { describe, expect, it } from "vitest";
import { programData } from "./v03-program-data.js";

describe("finalized program log frames", () => {
  const lines = [
    "Program A invoke [1]",
    "Program data: YQ==",
    "Program B invoke [2]",
    "Program A invoke [3]",
    "Program data: Yg==",
    "Program A success",
    "Program B failed: example",
    "Program data: Yw==",
    "Program A success",
  ];
  it("discards bytes from reverted parents and preserves log ordinals", () => {
    expect(
      programData({ err: null, logMessages: lines }, "A").map((x) => [
        x.index,
        x.bytes.toString(),
      ]),
    ).toEqual([
      [1, "a"],
      [7, "c"],
    ]);
  });
  it("retains failed transaction bytes for diagnostic callers", () => {
    expect(
      programData({ err: {}, logMessages: lines }, "A").map((x) =>
        x.bytes.toString(),
      ),
    ).toEqual(["a", "b", "c"]);
  });
  it("rejects incomplete successful logs", () => {
    expect(() =>
      programData({ err: null, logMessages: lines.slice(0, -1) }, "A"),
    ).toThrow();
  });
});

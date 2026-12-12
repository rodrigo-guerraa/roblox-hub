import { describe, expect, it } from "vitest";
import type { UnitComparison } from "../src/compare.ts";
import { formatStatus, summarize } from "../src/report.ts";

const sha = (char: string) => char.repeat(40);

const units: UnitComparison[] = [
  {
    id: "core/data",
    version: "0.1.0",
    commit: sha("a"),
    state: "behind",
    files: [
      { path: "src/a.lua", from: "x/a.lua", state: "current", estimated: false },
      { path: "src/b.lua", from: "x/b.lua", state: "edited", estimated: true },
      { path: "src/c.lua", from: "x/c.lua", state: "behind", estimated: false },
    ],
  },
  { id: "ui/kit", version: null, commit: sha("b"), state: "current", files: [] },
];

describe("formatStatus", () => {
  it("lists the most pressing files first, hides current ones and ends with a summary", () => {
    expect(formatStatus(units)).toBe(
      [
        "core/data  (copied at 0.1.0, aaaaaaa)  behind",
        "  behind      src/c.lua  (the source changed it: copy it again)",
        "  edited      src/b.lua  (changed in the copy: worth porting back?; copy point estimated)",
        "",
        "ui/kit  (copied at bbbbbbb)  current",
        "",
        "2 units: 1 behind, 1 current",
      ].join("\n"),
    );
  });

  it("shows current files with all", () => {
    expect(formatStatus(units, true)).toContain("  current     src/a.lua");
  });
});

describe("summarize", () => {
  it("counts a single unit in the singular", () => {
    expect(summarize(units.slice(1))).toBe("1 unit: 1 current");
  });

  it("handles a record with no units", () => {
    expect(summarize([])).toBe("0 units");
  });
});

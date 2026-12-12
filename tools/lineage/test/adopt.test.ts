import { describe, expect, it } from "vitest";
import { reconstruct, type Snapshot } from "../src/adopt.ts";
import { createLayout } from "../src/config.ts";

const sha = (char: string) => char.repeat(40);
const layout = createLayout({
  lineage: 1,
  units: "systems/*/*",
  map: [{ from: "server/", to: "src/server/" }],
  configured: [],
});

const DATA = "systems/core/data/server/Data.server.lua";
const SAVE = "systems/core/data/server/Save.server.lua";

/** Source history, newest first: c3 changed Data, c2 changed nothing in it, c1 started it. */
const history: Snapshot[] = [
  {
    sha: sha("3"),
    date: "2026-03-01T00:00:00.000Z",
    tree: new Map([
      [DATA, sha("b")],
      [SAVE, sha("s")],
    ]),
  },
  {
    sha: sha("2"),
    date: "2026-02-01T00:00:00.000Z",
    tree: new Map([
      [DATA, sha("a")],
      [SAVE, sha("s")],
    ]),
  },
  {
    sha: sha("1"),
    date: "2026-01-01T00:00:00.000Z",
    tree: new Map([
      [DATA, sha("a")],
      [SAVE, sha("s")],
    ]),
  },
];

describe("reconstruct", () => {
  it("picks the commit whose files match the copy, not simply the newest", () => {
    const copy = new Map([
      ["src/server/Data.server.lua", sha("a")],
      ["src/server/Save.server.lua", sha("s")],
    ]);
    const { found } = reconstruct(history, copy, layout);
    expect(found["core/data"]).toEqual({
      commit: sha("2"),
      exact: 2,
      files: {
        "src/server/Data.server.lua": { from: DATA, blob: sha("a") },
        "src/server/Save.server.lua": { from: SAVE, blob: sha("s") },
      },
    });
  });

  it("breaks a tie with the newest commit made before the copy first had the files", () => {
    const copy = new Map([["src/server/Data.server.lua", sha("a")]]);
    const addedAt = new Map([["src/server/Data.server.lua", "2026-01-15T00:00:00.000Z"]]);
    expect(reconstruct(history, copy, layout, addedAt).found["core/data"]?.commit).toBe(sha("1"));
    expect(reconstruct(history, copy, layout).found["core/data"]?.commit).toBe(sha("2"));
  });

  it("falls back to the newest tied commit when the copy is older than all of them", () => {
    const copy = new Map([["src/server/Save.server.lua", sha("s")]]);
    const addedAt = new Map([["src/server/Save.server.lua", "2025-06-01T00:00:00.000Z"]]);
    expect(reconstruct(history, copy, layout, addedAt).found["core/data"]?.commit).toBe(sha("3"));
  });

  it("records an edited file at the chosen commit and marks it estimated", () => {
    const copy = new Map([
      ["src/server/Data.server.lua", sha("e")],
      ["src/server/Save.server.lua", sha("s")],
    ]);
    const found = reconstruct(history, copy, layout).found["core/data"];
    expect(found?.exact).toBe(1);
    expect(found?.files["src/server/Data.server.lua"]).toEqual({
      from: DATA,
      blob: sha("b"),
      estimated: true,
    });
  });

  it("leaves out a unit none of whose files ever matched", () => {
    const copy = new Map([
      ["src/server/Data.server.lua", sha("x")],
      ["src/server/Other.lua", sha("y")],
    ]);
    expect(reconstruct(history, copy, layout)).toEqual({ found: {}, unmatched: ["core/data"] });
  });

  it("finds a file the source moved between units, by where it lands in the copy", () => {
    const moved: Snapshot[] = [
      {
        sha: sha("5"),
        date: "2026-05-01T00:00:00.000Z",
        tree: new Map([["systems/core/save/server/Data.server.lua", sha("a")]]),
      },
      ...history.slice(1),
    ];
    const copy = new Map([["src/server/Data.server.lua", sha("a")]]);
    const { found } = reconstruct(moved, copy, layout);
    expect(Object.keys(found).sort()).toEqual(["core/data", "core/save"]);
    expect(found["core/save"]?.files["src/server/Data.server.lua"]?.from).toBe(
      "systems/core/save/server/Data.server.lua",
    );
  });
});

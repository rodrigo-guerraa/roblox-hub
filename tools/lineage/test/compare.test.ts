import { describe, expect, it } from "vitest";
import { compareCopy, compareFile, type Tree } from "../src/compare.ts";
import { createLayout } from "../src/config.ts";
import type { Manifest } from "../src/manifest.ts";

const sha = (char: string) => char.repeat(40);
const [COPIED, SOURCE, COPY] = [sha("1"), sha("2"), sha("3")];

describe("compareFile", () => {
  it.each([
    ["neither side changed it", COPIED, COPIED, false, "current"],
    ["both made the same change", SOURCE, SOURCE, false, "current"],
    ["only the source changed it", SOURCE, COPIED, false, "behind"],
    ["only the copy changed it", COPIED, COPY, false, "edited"],
    ["only the copy changed a settings file", COPIED, COPY, true, "configured"],
    ["the source changed a settings file the copy left alone", SOURCE, COPIED, true, "behind"],
    ["both changed it differently", SOURCE, COPY, false, "diverged"],
    ["both changed a settings file", SOURCE, COPY, true, "diverged"],
    ["the copy deleted it", SOURCE, undefined, false, "removed"],
    ["the source deleted it", undefined, COPIED, false, "retired"],
  ] as const)("%s: %s", (_, source, copy, configured, expected) => {
    expect(compareFile(COPIED, source, copy, configured)).toBe(expected);
  });
});

describe("compareCopy", () => {
  const layout = createLayout({
    lineage: 1,
    units: "systems/*/*",
    map: [
      { from: "server/", to: "src/server/" },
      { from: "shared/", to: "src/shared/" },
    ],
    configured: ["shared/*Config.lua"],
  });

  const manifest: Manifest = {
    lineage: 1,
    source: "octo-dev/toolkit",
    units: {
      "core/data": {
        version: "0.1.0",
        commit: sha("c"),
        files: {
          "src/server/Data.server.lua": {
            from: "systems/core/data/server/Data.server.lua",
            blob: sha("a"),
          },
          "src/shared/DataConfig.lua": {
            from: "systems/core/data/shared/DataConfig.lua",
            blob: sha("b"),
          },
        },
      },
      "core/old": {
        version: "0.1.0",
        commit: sha("c"),
        files: {
          "src/server/Old.server.lua": {
            from: "systems/core/old/server/Old.server.lua",
            blob: sha("d"),
            estimated: true,
          },
        },
      },
    },
  };

  const source: Tree = new Map([
    ["systems/core/data/README.md", sha("e")],
    ["systems/core/data/server/Data.server.lua", sha("a")],
    ["systems/core/data/shared/DataConfig.lua", sha("b")],
    ["systems/core/data/shared/Saves.lua", sha("f")],
    ["systems/ui/kit/shared/UIConfig.lua", sha("9")],
  ]);

  const copy: Tree = new Map([
    ["src/server/Data.server.lua", sha("a")],
    ["src/shared/DataConfig.lua", sha("8")],
    ["src/server/Old.server.lua", sha("d")],
    ["src/server/GameOnly.server.lua", sha("7")],
  ]);

  const result = compareCopy(manifest, layout, source, copy);

  it("reports each recorded unit, sorted, with its most pressing state", () => {
    expect(result.map(({ id, state }) => ({ id, state }))).toEqual([
      { id: "core/data", state: "added" },
      { id: "core/old", state: "retired" },
    ]);
  });

  it("compares every recorded file, and lists files the source added since", () => {
    expect(result[0]?.files).toEqual([
      {
        path: "src/server/Data.server.lua",
        from: "systems/core/data/server/Data.server.lua",
        state: "current",
        estimated: false,
      },
      {
        path: "src/shared/DataConfig.lua",
        from: "systems/core/data/shared/DataConfig.lua",
        state: "configured",
        estimated: false,
      },
      {
        path: "src/shared/Saves.lua",
        from: "systems/core/data/shared/Saves.lua",
        state: "added",
        estimated: false,
      },
    ]);
  });

  it("marks files whose copy point was estimated", () => {
    expect(result[1]?.files).toEqual([
      {
        path: "src/server/Old.server.lua",
        from: "systems/core/old/server/Old.server.lua",
        state: "retired",
        estimated: true,
      },
    ]);
  });

  it("ignores the copy's own files and source units it never took", () => {
    const paths = result.flatMap((unit) => unit.files.map((file) => file.path));
    expect(paths).not.toContain("src/server/GameOnly.server.lua");
    expect(paths).not.toContain("src/shared/UIConfig.lua");
  });

  it("reports a unit with nothing to do as current", () => {
    const [data] = compareCopy(
      { ...manifest, units: { "core/data": { version: "0.1.0", commit: sha("c"), files: {} } } },
      layout,
      new Map([["systems/core/data/README.md", sha("e")]]),
      new Map(),
    );
    expect(data?.state).toBe("current");
  });
});

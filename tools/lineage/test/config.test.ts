import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { createLayout, parseConfig, sourceLayout } from "../src/config.ts";
import { LineageError } from "../src/errors.ts";

const config = {
  lineage: 1 as const,
  units: "systems/*/*",
  map: [
    { from: "server/", to: "src/server/" },
    { from: "shared/", to: "src/shared/" },
    { from: "shared/ui/", to: "src/client/ui/" },
  ],
  configured: ["shared/*Config.lua"],
};

describe("parseConfig", () => {
  it("reads a valid file and normalises folders", () => {
    const parsed = parseConfig(
      JSON.stringify({ ...config, map: [{ from: "server", to: "src/server" }] }),
    );
    expect(parsed.map).toEqual([{ from: "server/", to: "src/server/" }]);
    expect(parsed.release).toEqual({ watch: [], features: ["**"] });
  });

  it("reads release settings, alone or beside a layout", () => {
    const release = {
      watch: [
        {
          name: "Save version",
          files: "src/**/DataConfig.lua",
          pattern: "VERSION = (\\d+)",
          major: true,
        },
      ],
      features: ["src/**"],
    };
    expect(parseConfig(JSON.stringify({ lineage: 1, release }))).toEqual({ lineage: 1, release });
    expect(parseConfig(JSON.stringify({ ...config, release })).release).toEqual(release);
  });

  it("calls a file without units and map not a source", () => {
    expect(() => sourceLayout(parseConfig('{"lineage":1}'), "octo-dev/game")).toThrow(
      /octo-dev\/game's lineage\.config\.json has no "units" and "map"/,
    );
  });

  it("defaults configured to none", () => {
    const text = JSON.stringify({ ...config, configured: undefined });
    expect(parseConfig(text).configured).toEqual([]);
  });

  it.each([
    ["not JSON", "{", /not valid JSON/],
    ["a wrong version", JSON.stringify({ ...config, lineage: 2 }), /lineage must be 1/],
    ["an unknown field", JSON.stringify({ ...config, extra: 1 }), /unknown field: extra/],
    ["units without a *", JSON.stringify({ ...config, units: "systems" }), /units must be/],
    ["units with a partial glob", JSON.stringify({ ...config, units: "systems/a*" }), /units/],
    [
      "a map that leaves the unit",
      JSON.stringify({ ...config, map: [{ from: "../x", to: "y" }] }),
      /without "\.\."/,
    ],
    [
      "a map entry that isn't an object",
      JSON.stringify({ ...config, map: ["server/"] }),
      /map\[0\] must be an object/,
    ],
    [
      "a watch pattern without a group",
      JSON.stringify({
        lineage: 1,
        release: { watch: [{ name: "x", files: "*", pattern: "\\d+" }] },
      }),
      /needs a group/,
    ],
    [
      "a watch pattern that isn't a regular expression",
      JSON.stringify({ lineage: 1, release: { watch: [{ name: "x", files: "*", pattern: "(" }] } }),
      /not a valid regular expression/,
    ],
  ])("rejects %s", (_, text, message) => {
    expect(() => parseConfig(text)).toThrow(LineageError);
    expect(() => parseConfig(text)).toThrow(message);
  });
});

describe("layout", () => {
  const layout = createLayout(config);
  const paths = [
    "README.md",
    "systems/CONVENTIONS.md",
    "systems/core/README.md",
    "systems/core/data/README.md",
    "systems/core/data/server/DataService.server.lua",
    "systems/ui/kit/shared/UIConfig.lua",
    "systems/ui/kit/shared/ui/Button.lua",
  ];

  it("finds one unit per matching folder, named after the * segments", () => {
    expect(layout.units(paths)).toEqual([
      { id: "core/data", root: "systems/core/data" },
      { id: "ui/kit", root: "systems/ui/kit" },
    ]);
  });

  it("maps files by folder, longest prefix first, and leaves unmapped files out", () => {
    const [data, kit] = layout.units(paths);
    if (!data || !kit) throw new Error("units missing");
    expect(layout.destination(data, "systems/core/data/server/DataService.server.lua")).toBe(
      "src/server/DataService.server.lua",
    );
    expect(layout.destination(kit, "systems/ui/kit/shared/ui/Button.lua")).toBe(
      "src/client/ui/Button.lua",
    );
    expect(layout.destination(data, "systems/core/data/README.md")).toBeNull();
    expect(layout.destination(data, "systems/ui/kit/shared/UIConfig.lua")).toBeNull();
  });

  it("knows which files copies are meant to edit", () => {
    const kit = { id: "ui/kit", root: "systems/ui/kit" };
    expect(layout.isConfigured(kit, "systems/ui/kit/shared/UIConfig.lua")).toBe(true);
    expect(layout.isConfigured(kit, "systems/ui/kit/shared/ui/Button.lua")).toBe(false);
  });
});

describe("the hub's own lineage.config.json", () => {
  const hub = parseConfig(
    readFileSync(new URL("../../../lineage.config.json", import.meta.url), "utf8"),
  );
  const layout = sourceLayout(hub, "the hub");
  const data = { id: "core/data", root: "systems/core/data" };

  it("follows the folder layout in systems/CONVENTIONS.md", () => {
    expect(layout.destination(data, "systems/core/data/server/DataService.server.lua")).toBe(
      "src/server/DataService.server.lua",
    );
    expect(layout.destination(data, "systems/core/data/tests/SaveMigrations.spec.lua")).toBe(
      "tests/SaveMigrations.spec.lua",
    );
    expect(layout.destination(data, "systems/core/data/README.md")).toBeNull();
  });

  it("treats settings and the save template as the game's to edit", () => {
    expect(layout.isConfigured(data, "systems/core/data/shared/DataConfig.lua")).toBe(true);
    expect(layout.isConfigured(data, "systems/core/data/shared/DataTemplate.lua")).toBe(true);
    expect(layout.isConfigured(data, "systems/core/data/server/DataService.server.lua")).toBe(
      false,
    );
  });
});

describe("the game template's lineage.config.json", () => {
  const read = (path: string) => readFileSync(new URL(`../../../${path}`, import.meta.url), "utf8");
  const { release } = parseConfig(read("template/lineage.config.json"));
  const values = (name: string, text: string) => {
    const watch = release.watch.find((w) => w.name.startsWith(name));
    return [...text.matchAll(new RegExp(watch?.pattern ?? "$^", "g"))].map((m) => m[1]);
  };

  it("watches the save version the data system defines", () => {
    expect(values("Save version", read("systems/core/data/shared/DataConfig.lua"))).toEqual(["1"]);
  });

  it("watches the ids the monetization and live-ops settings hold", () => {
    expect(
      values("Roblox ids", read("systems/monetization/gamepasses/shared/GamepassConfig.lua")),
    ).toEqual(["0", "0", "0"]);
    expect(
      values("Roblox ids", read("systems/liveops/group-rewards/shared/GroupRewardsConfig.lua")),
    ).toEqual(["0"]);
  });
});

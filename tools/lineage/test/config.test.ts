import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { createLayout, parseConfig, type ConfigFile } from "../src/config.ts";
import { LineageError } from "../src/errors.ts";

const config: ConfigFile = {
  lineage: 1,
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
  const layout = createLayout(hub);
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

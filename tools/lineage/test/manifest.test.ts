import { describe, expect, it } from "vitest";
import { LineageError } from "../src/errors.ts";
import { formatManifest, parseManifest, type Manifest } from "../src/manifest.ts";

const sha = (char: string) => char.repeat(40);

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
          estimated: true,
        },
      },
    },
  },
};

describe("lineage.json", () => {
  it("survives a write and a read unchanged", () => {
    expect(parseManifest(formatManifest(manifest))).toEqual(manifest);
  });

  it("is written with sorted keys and a final newline, so diffs stay small", () => {
    const text = formatManifest({
      ...manifest,
      units: { "z/last": { version: null, commit: sha("d"), files: {} }, ...manifest.units },
    });
    expect(text.endsWith("}\n")).toBe(true);
    expect(text.indexOf('"core/data"')).toBeLessThan(text.indexOf('"z/last"'));
    expect(text.indexOf('"blob"')).toBeLessThan(text.indexOf('"from"'));
  });

  it("accepts a unit copied before the source had versions", () => {
    const text = formatManifest({
      ...manifest,
      units: { "core/data": { version: null, commit: sha("c"), files: {} } },
    });
    expect(parseManifest(text).units["core/data"]?.version).toBeNull();
  });

  const broken = (change: (raw: Record<string, unknown>) => void) => {
    const raw = JSON.parse(formatManifest(manifest)) as Record<string, unknown>;
    change(raw);
    return JSON.stringify(raw);
  };
  type Json = Record<string, unknown>;
  const child = (parent: Json, key: string): Json => {
    const value = parent[key];
    if (typeof value !== "object" || value === null) throw new Error(`no ${key} in the fixture`);
    return value as Json;
  };
  const unit = (raw: Json) => child(child(raw, "units"), "core/data");

  it.each([
    ["a wrong version", broken((raw) => (raw.lineage = 2)), /lineage must be 1/],
    ["a source that isn't owner/name", broken((raw) => (raw.source = "toolkit")), /owner\/name/],
    ["a short commit", broken((raw) => (unit(raw).commit = "abc123")), /40-character/],
    [
      "a version that isn't semver",
      broken((raw) => (unit(raw).version = "v1")),
      /MAJOR\.MINOR\.PATCH/,
    ],
    ["an unknown unit field", broken((raw) => (unit(raw).notes = "x")), /unknown field: notes/],
    [
      "estimated set to false",
      broken((raw) => {
        child(child(unit(raw), "files"), "src/server/Data.server.lua").estimated = false;
      }),
      /estimated must be true or left out/,
    ],
  ])("rejects %s, naming where", (_, text, message) => {
    expect(() => parseManifest(text)).toThrow(LineageError);
    expect(() => parseManifest(text)).toThrow(message);
  });
});

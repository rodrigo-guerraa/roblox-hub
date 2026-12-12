import { readFileSync } from "node:fs";
import { join } from "node:path";
import { afterAll, describe, expect, it } from "vitest";
import { parseManifest } from "../src/manifest.ts";
import { run } from "../src/program.ts";
import { fakeGitHub, testEnvironment } from "./fake-github.ts";
import { gitFixture } from "./git-fixture.ts";

const CONFIG = JSON.stringify({
  lineage: 1,
  units: "systems/*/*",
  map: [
    { from: "server/", to: "src/server/" },
    { from: "shared/", to: "src/shared/" },
  ],
  configured: ["shared/*Config.lua"],
});

// A source with one unit (January 1-2), copied by a game (January 10-11), after which both move on.
const source = gitFixture();
source.git("remote", "add", "origin", "https://github.com/octo-dev/toolkit.git");
source.commit({
  "lineage.config.json": CONFIG,
  VERSION: "0.1.0\n",
  "systems/core/data/README.md": "docs\n",
  "systems/core/data/server/Data.server.lua": "data v1\n",
  "systems/core/data/server/Save.server.lua": "save v1\n",
  "systems/core/data/shared/DataConfig.lua": "config v1\n",
});
const copiedAt = source.commit({ "systems/core/data/server/Save.server.lua": "save v2\n" });

const game = gitFixture(10);
game.commit({
  "src/server/Data.server.lua": "data v1\n",
  "src/server/Save.server.lua": "save v2\n",
  "src/shared/DataConfig.lua": "config v1\n",
  "src/server/Game.server.lua": "the game's own\n",
});
game.commit({
  "src/shared/DataConfig.lua": "config for this game\n",
  "src/server/Save.server.lua": "save v2, edited by the game\n",
});
source.commit({
  VERSION: "0.2.0\n",
  "systems/core/data/server/Data.server.lua": "data v2\n",
  "systems/core/data/server/Save.server.lua": "save v3\n",
  "systems/core/data/shared/Migrations.lua": "new file\n",
});

afterAll(() => {
  source.remove();
  game.remove();
});

const environment = () => testEnvironment({ fetch: fakeGitHub({}).fetch });

describe("lineage adopt", () => {
  it("works out the copy point and records it, without touching GitHub", async () => {
    const out = join(game.folder, "record.json");
    const { environment: env, out: printed, err } = environment();

    expect(await run(["adopt", game.folder, "--source", source.folder, "--out", out], env)).toBe(0);

    const manifest = parseManifest(readFileSync(out, "utf8"));
    expect(manifest.source).toBe("octo-dev/toolkit");
    expect(manifest.units["core/data"]?.commit).toBe(copiedAt);
    expect(manifest.units["core/data"]?.version).toBe("0.1.0");
    expect(Object.keys(manifest.units["core/data"]?.files ?? {}).sort()).toEqual([
      "src/server/Data.server.lua",
      "src/server/Save.server.lua",
      "src/shared/DataConfig.lua",
    ]);
    expect(printed.join("\n")).toMatch(
      /core\/data +copied at 0\.1\.0 [0-9a-f]{7} +3 files, 2 estimated/,
    );
    expect(err).toEqual([`Wrote ${out}.`]);
  });

  it("won't replace an existing record without --force", async () => {
    const out = join(game.folder, "record.json");
    const { environment: env, err } = environment();
    expect(await run(["adopt", game.folder, "--source", source.folder, "--out", out], env)).toBe(1);
    expect(err[0]).toMatch(/already exists; add --force/);
  });
});

describe("lineage status", () => {
  it("reports which side moved for every recorded file", async () => {
    const record = join(game.folder, "record.json");
    const { environment: env, out } = environment();

    expect(
      await run(
        ["status", game.folder, "--source", source.folder, "--manifest", record, "--json"],
        env,
      ),
    ).toBe(0);

    const [unit] = JSON.parse(out.join("\n")) as {
      id: string;
      state: string;
      files: { path: string; state: string }[];
    }[];
    expect(unit?.state).toBe("diverged");
    expect(Object.fromEntries(unit?.files.map((f) => [f.path, f.state]) ?? [])).toEqual({
      "src/server/Data.server.lua": "behind",
      "src/server/Save.server.lua": "diverged",
      "src/shared/DataConfig.lua": "configured",
      "src/shared/Migrations.lua": "added",
    });
  });

  it("explains how to start when the copy has no committed record", async () => {
    const { environment: env, err } = environment();
    expect(await run(["status", game.folder, "--source", source.folder], env)).toBe(1);
    expect(err[0]).toMatch(/has no committed lineage\.json\. Create one with `lineage adopt`/);
  });

  it("refuses a source without a layout file", async () => {
    const { environment: env, err } = environment();
    expect(
      await run(
        ["adopt", source.folder, "--source", game.folder, "--out", join(game.folder, "x.json")],
        env,
      ),
    ).toBe(1);
    expect(err[0]).toMatch(/no GitHub remote named origin|no lineage\.config\.json/);
  });

  it("rejects a place that is neither a folder nor owner/name", async () => {
    const { environment: env, err } = environment();
    expect(await run(["status", "no such place"], env)).toBe(1);
    expect(err[0]).toMatch(/neither a folder nor a GitHub repository/);
  });
});

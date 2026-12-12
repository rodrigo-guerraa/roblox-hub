import { afterAll, describe, expect, it } from "vitest";
import type { Manifest } from "../src/manifest.ts";
import { run } from "../src/program.ts";
import {
  bump,
  diffUnits,
  parseVersion,
  planRelease,
  readableSubject,
  releaseNotes,
} from "../src/release.ts";
import { LocalRepository } from "../src/repository.ts";
import { fakeGitHub, testEnvironment } from "./fake-github.ts";
import { gitFixture } from "./git-fixture.ts";

const sha = (char: string) => char.repeat(40);

describe("versions", () => {
  it("reads release tags only", () => {
    expect(parseVersion("v1.2.3")).toEqual({ major: 1, minor: 2, patch: 3 });
    expect(parseVersion("1.2.3")).toEqual({ major: 1, minor: 2, patch: 3 });
    for (const tag of ["v1.2", "v01.2.3", "v1.2.3-beta", "release-1"]) {
      expect(parseVersion(tag)).toBeNull();
    }
  });

  it("bumps one part and resets the ones after it", () => {
    const version = { major: 1, minor: 4, patch: 2 };
    expect(bump(version, "major")).toEqual({ major: 2, minor: 0, patch: 0 });
    expect(bump(version, "minor")).toEqual({ major: 1, minor: 5, patch: 0 });
    expect(bump(version, "patch")).toEqual({ major: 1, minor: 4, patch: 3 });
  });
});

describe("readableSubject", () => {
  it.each([
    ["Merge branch 'refs/heads/claude/run-fix': the run fix", "the run fix"],
    ["Merge branch 'feature' into main: a feature", "a feature"],
    ["Merge branch 'feature'", "Merge branch 'feature'"],
    ["Merge pull request #4 from octo-dev/feature", "Merge pull request #4 from octo-dev/feature"],
    ["Fix the shop: prices", "Fix the shop: prices"],
  ])("%s", (subject, readable) => {
    expect(readableSubject(subject)).toBe(readable);
  });
});

describe("diffUnits", () => {
  const record = (units: Record<string, string>): Manifest => ({
    lineage: 1,
    source: "octo-dev/toolkit",
    units: Object.fromEntries(
      Object.entries(units).map(([id, commit]) => [id, { version: null, commit, files: {} }]),
    ),
  });

  it("lists units recopied, newly recorded and dropped, and skips unchanged ones", () => {
    expect(
      diffUnits(
        record({ a: sha("1"), b: sha("1"), c: sha("1") }),
        record({ a: sha("2"), b: sha("1"), d: sha("2") }),
      ),
    ).toEqual([
      {
        id: "a",
        before: { version: null, commit: sha("1") },
        after: { version: null, commit: sha("2") },
      },
      { id: "c", before: { version: null, commit: sha("1") }, after: null },
      { id: "d", before: null, after: { version: null, commit: sha("2") } },
    ]);
    expect(diffUnits(null, null)).toEqual([]);
  });
});

describe("releaseNotes", () => {
  const plan = {
    commit: sha("2"),
    previous: { tag: "v1.0.0", version: "1.0.0", commit: sha("1") },
    version: "2.0.0",
    tag: "v2.0.0",
    reason: "major: Save version changed",
    commits: [{ sha: sha("2"), date: "", subject: "Merge branch 'x': New shop" }],
    watches: [
      { name: "Save version", major: true, before: ["1"], after: ["2"] },
      { name: "Ids", major: false, before: ["10", "11", "11"], after: ["11", "12"] },
      { name: "Unchanged", major: false, before: ["5"], after: ["5"] },
    ],
    units: [
      {
        id: "core/data",
        before: { version: "0.1.0", commit: sha("a") },
        after: { version: "0.2.0", commit: sha("b") },
      },
    ],
    features: ["src/Shop.lua"],
  };

  it("leads with what a rollback needs to know", () => {
    expect(releaseNotes(plan)).toBe(
      [
        "### Rolling back",
        "",
        "Republishing v1.0.0 does **not** undo this release: Save version changed, and older code can't read what this version writes.",
        "",
        "- **Save version**: 1 → 2",
        "- **Ids**: added 12; removed 10, 11",
        "",
        "### Copied code since v1.0.0",
        "",
        "- `core/data`: 0.1.0 (aaaaaaa) → 0.2.0 (bbbbbbb)",
        "",
        "### New files",
        "",
        "- `src/Shop.lua`",
        "",
        "### Commits since v1.0.0",
        "",
        "- New shop (2222222)",
      ].join("\n"),
    );
  });

  it("says a release without major changes can be rolled back", () => {
    const notes = releaseNotes({ ...plan, watches: [], units: [], features: [] });
    expect(notes).toContain("Republishing v1.0.0 rolls this release back.");
    expect(notes).not.toContain("### New files");
  });

  it("cuts long lists short", () => {
    const many = Array.from({ length: 60 }, (_, i) => String(i));
    const notes = releaseNotes({
      ...plan,
      watches: [{ name: "Ids", major: false, before: [], after: many }],
      features: many.map((n) => `src/${n}.lua`),
      commits: many.map((n) => ({ sha: sha("3"), date: "", subject: n })),
    });
    expect(notes).toContain("19, and 40 more");
    expect(notes).toContain("- …and 30 more files");
    expect(notes).toContain("- …and 10 earlier commits");
  });
});

describe("planRelease and lineage release, on a real git repository", () => {
  const SETTINGS = JSON.stringify({
    lineage: 1,
    release: {
      watch: [
        {
          name: "Save version",
          files: "src/DataConfig.lua",
          pattern: "VERSION = (\\d+)",
          major: true,
        },
        { name: "Product ids", files: "src/*.lua", pattern: "id = (\\d+)" },
      ],
      features: ["src/**"],
    },
  });
  const game = gitFixture();
  const first = game.commit({
    "lineage.config.json": SETTINGS,
    "src/DataConfig.lua": "VERSION = 1\n",
    "src/Shop.lua": "id = 100\n",
  });
  const repository = new LocalRepository(game.folder);
  afterAll(() => {
    game.remove();
  });

  it("calls the first release 1.0.0 and lists the current values", async () => {
    const plan = await planRelease(repository);
    expect(plan).toMatchObject({ version: "1.0.0", previous: null, reason: "the first release" });
    expect(plan.notes).toContain("- **Save version**: 1");
    expect(plan.notes).toContain("- **Product ids**: 100");
  });

  it("proposes a patch, a minor or a major from what changed", async () => {
    game.git("tag", "v1.0.0", first);
    game.commit({ "docs/notes.md": "a new file outside src\n" }, "Write notes");
    expect((await planRelease(repository)).version).toBe("1.0.1");

    game.commit(
      { "src/Quests.lua": "quests\n", "src/Shop.lua": "id = 100\nid = 101\n" },
      "Add quests",
    );
    const minor = await planRelease(repository);
    expect(minor).toMatchObject({ version: "1.1.0", features: ["src/Quests.lua"] });
    expect(minor.notes).toContain("- **Product ids**: added 101");

    game.commit({ "src/DataConfig.lua": "VERSION = 2\n" }, "Save format 2");
    const major = await planRelease(repository);
    expect(major.version).toBe("2.0.0");
    expect(major.reason).toBe("major: Save version changed");
    expect(major.commits.map((c) => c.subject)).toEqual([
      "Save format 2",
      "Add quests",
      "Write notes",
    ]);
  });

  it("releases an older commit, or a chosen version, and refuses to go backwards", async () => {
    const quests = game.git("rev-parse", "HEAD~1");
    expect((await planRelease(repository, { commit: quests.slice(0, 7) })).version).toBe("1.1.0");
    expect((await planRelease(repository, { version: "3.0.0" })).reason).toBe("chosen");
    await expect(planRelease(repository, { version: "1.0.0" })).rejects.toThrow(
      /not after the last release, v1\.0\.0/,
    );
    await expect(planRelease(repository, { commit: first })).rejects.toThrow(
      /already released as v1\.0\.0/,
    );
    await expect(planRelease(repository, { commit: "fff0000" })).rejects.toThrow(
      /not a commit of the default branch/,
    );
  });

  it("asks before tagging, and creates nothing without a yes", async () => {
    const declined = testEnvironment({ fetch: fakeGitHub({}).fetch, answer: false });
    expect(await run(["release", game.folder], declined.environment)).toBe(0);
    expect(declined.questions[0]).toMatch(
      /create the annotated tag v2\.0\.0 on [0-9a-f]{7} in .*, holding these notes\. Go ahead\?/,
    );
    expect(declined.err).toEqual(["Nothing was created."]);

    const noTerminal = testEnvironment({ fetch: fakeGitHub({}).fetch });
    expect(await run(["release", game.folder], noTerminal.environment)).toBe(1);
    expect(noTerminal.err[0]).toMatch(/no terminal to ask in\. Add --yes/);

    const dryRun = testEnvironment({ fetch: fakeGitHub({}).fetch, answer: true });
    expect(await run(["release", game.folder, "--dry-run"], dryRun.environment)).toBe(0);
    expect(dryRun.questions).toEqual([]);
    expect(game.git("tag", "--list")).toBe("v1.0.0");
  });

  it("tags the commit with the notes when told to", async () => {
    const { environment, out, err } = testEnvironment({ fetch: fakeGitHub({}).fetch });
    expect(await run(["release", game.folder, "--yes"], environment)).toBe(0);
    expect(out[0]).toMatch(
      /: v2\.0\.0 at [0-9a-f]{7} \(major: Save version changed; 3 commits since v1\.0\.0\)/,
    );
    expect(err[0]).toMatch(
      /Created the tag v2\.0\.0 in .*\. Push it with: git push origin v2\.0\.0/,
    );
    expect(game.git("tag", "--list", "--format=%(contents:subject)", "v2.0.0")).toBe("v2.0.0");
    expect(game.git("tag", "--list", "--format=%(contents:body)", "v2.0.0")).toContain(
      "### Rolling back",
    );
    expect(await repository.tags()).toContainEqual({
      name: "v2.0.0",
      commit: game.git("rev-parse", "HEAD"),
    });
    expect((await planRelease(repository).catch((e: unknown) => e)) as Error).toMatchObject({
      message: expect.stringMatching(/already released as v2\.0\.0/) as string,
    });
  });
});

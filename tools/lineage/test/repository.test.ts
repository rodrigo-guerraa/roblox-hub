import { describe, expect, it } from "vitest";
import { LineageError } from "../src/errors.ts";
import { createGitHub } from "../src/github.ts";
import { firstParents, GitHubRepository, githubNameFromUrl } from "../src/repository.ts";
import { fakeGitHub } from "./fake-github.ts";

const sha = (char: string) => char.repeat(40);

describe("firstParents", () => {
  it("follows first parents only, so a merged branch's own commits are left out", () => {
    const parents = new Map([
      [sha("m"), sha("2")], // merge of 2 and b
      [sha("b"), sha("1")],
      [sha("2"), sha("1")],
      [sha("1"), undefined],
    ]);
    expect(firstParents(sha("m"), parents)).toEqual([sha("m"), sha("2"), sha("1")]);
  });
});

describe("githubNameFromUrl", () => {
  it.each([
    ["https://github.com/octo-dev/toolkit.git", "octo-dev/toolkit"],
    ["https://github.com/octo-dev/toolkit", "octo-dev/toolkit"],
    ["git@github.com:octo-dev/tool.kit.git", "octo-dev/tool.kit"],
    ["ssh://git@github.com/octo-dev/toolkit.git", "octo-dev/toolkit"],
    ["https://gitlab.com/octo-dev/toolkit.git", null],
  ])("%s → %s", (url, name) => {
    expect(githubNameFromUrl(url)).toBe(name);
  });
});

describe("GitHubRepository", () => {
  const commit = (id: string, parents: string[], date: string) => ({
    sha: sha(id),
    parents: parents.map((p) => ({ sha: sha(p) })),
    commit: { committer: { date } },
  });

  const routes = {
    "GET /repos/octo-dev/toolkit": { body: { default_branch: "main" } },
    "GET /repos/octo-dev/toolkit/branches/main": { body: { commit: { sha: sha("m") } } },
    "GET /repos/octo-dev/toolkit/commits": {
      body: [
        commit("m", ["2", "b"], "2026-01-04T00:00:00Z"),
        commit("b", ["1"], "2026-01-03T00:00:00Z"),
        commit("2", ["1"], "2026-01-02T00:00:00+02:00"),
        commit("1", [], "2026-01-01T00:00:00Z"),
      ],
    },
    [`GET /repos/octo-dev/toolkit/git/trees/${sha("m")}`]: {
      body: {
        truncated: false,
        tree: [
          { path: "systems", type: "tree", sha: sha("t") },
          { path: "VERSION", type: "blob", sha: sha("v") },
        ],
      },
    },
    [`GET /repos/octo-dev/toolkit/git/blobs/${sha("v")}`]: {
      body: { content: Buffer.from("0.2.0\n").toString("base64"), encoding: "base64" },
    },
    [`GET /repos/octo-dev/toolkit/git/trees/${sha("2")}`]: { body: { truncated: true, tree: [] } },
  };

  const open = (fake = fakeGitHub(routes)) =>
    new GitHubRepository(createGitHub("t0ken", { fetch: fake.fetch }), "octo-dev", "toolkit");

  it("lists the default branch's first-parent history with UTC dates", async () => {
    expect(await open().history()).toEqual([
      { sha: sha("m"), date: "2026-01-04T00:00:00.000Z" },
      { sha: sha("2"), date: "2026-01-01T22:00:00.000Z" },
      { sha: sha("1"), date: "2026-01-01T00:00:00.000Z" },
    ]);
  });

  it("reads files only, and text through their blobs", async () => {
    const repository = open();
    expect([...(await repository.tree(sha("m")))]).toEqual([["VERSION", sha("v")]]);
    expect(await repository.readText(sha("m"), "VERSION")).toBe("0.2.0\n");
    expect(await repository.readText(sha("m"), "missing")).toBeNull();
  });

  it("asks GitHub for each tree once", async () => {
    const fake = fakeGitHub(routes);
    const repository = open(fake);
    await repository.tree(sha("m"));
    await repository.readText(sha("m"), "VERSION");
    expect(fake.requests.filter((r) => r.path.includes("/git/trees/"))).toHaveLength(1);
  });

  it("refuses a tree GitHub had to cut short", async () => {
    await expect(open().tree(sha("2"))).rejects.toThrow(/too large/);
  });

  it("explains a repository it can't see", async () => {
    const repository = new GitHubRepository(
      createGitHub("t0ken", { fetch: fakeGitHub({}).fetch }),
      "octo-dev",
      "private",
    );
    await expect(repository.head()).rejects.toThrow(LineageError);
    await expect(repository.head()).rejects.toThrow(
      /no repository octo-dev\/private that this token can read/,
    );
  });
});

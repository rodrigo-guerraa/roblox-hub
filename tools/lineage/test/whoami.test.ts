import { describe, expect, it } from "vitest";
import { run } from "../src/program.ts";
import { fakeGitHub, testEnvironment } from "./fake-github.ts";

const user = { login: "octo-dev", name: "Octo Dev" };
const rateHeaders = {
  "x-ratelimit-remaining": "4990",
  "x-ratelimit-limit": "5000",
  "x-ratelimit-reset": "1800000000",
};

describe("lineage whoami", () => {
  it("prints the account, the token's source and the rate limit", async () => {
    const github = fakeGitHub({
      "GET /user": { body: user, headers: { ...rateHeaders, "x-oauth-scopes": "repo, workflow" } },
    });
    const { environment, out, err } = testEnvironment({ fetch: github.fetch, ghToken: "t0ken" });

    expect(await run(["whoami"], environment)).toBe(0);
    expect(err).toEqual([]);
    expect(out.join("\n")).toBe(
      [
        "Signed in to GitHub as octo-dev (Octo Dev)",
        "Token:      GitHub CLI login",
        "Scopes:     repo, workflow",
        "Rate limit: 4990 of 5000 requests left, resets 2027-01-15T08:00:00.000Z",
      ].join("\n"),
    );
    expect(github.requests).toEqual([
      { method: "GET", path: "/user", authorization: "token t0ken" },
    ]);
  });

  it("prints JSON with --json, saying when a token reports no scopes", async () => {
    const github = fakeGitHub({ "GET /user": { body: { ...user, name: null } } });
    const { environment, out } = testEnvironment({
      fetch: github.fetch,
      env: { GITHUB_TOKEN: "t0ken" },
    });

    expect(await run(["whoami", "--json"], environment)).toBe(0);
    expect(JSON.parse(out.join("\n"))).toEqual({
      login: "octo-dev",
      name: null,
      tokenSource: "GITHUB_TOKEN",
      scopes: null,
      rateLimit: null,
    });
  });

  it("explains a rejected token without a stack trace or Octokit's request log", async () => {
    const github = fakeGitHub({
      "GET /user": { status: 401, body: { message: "Bad credentials" } },
    });
    const { environment, out, err } = testEnvironment({
      fetch: github.fetch,
      env: { GH_TOKEN: "expired" },
    });

    expect(await run(["whoami"], environment)).toBe(1);
    expect(out).toEqual([]);
    expect(err).toEqual([
      "lineage: GitHub rejected the token from the GH_TOKEN environment variable. Sign in again with `gh auth login`, or replace the token.",
    ]);
  });

  it("never sends a request without a token", async () => {
    const github = fakeGitHub({});
    const { environment, err } = testEnvironment({ fetch: github.fetch });

    expect(await run(["whoami"], environment)).toBe(1);
    expect(err[0]).toMatch(/No GitHub token found/);
    expect(github.requests).toEqual([]);
  });
});

describe("lineage", () => {
  it("exits 1 on an unknown command", async () => {
    const { environment, err } = testEnvironment({ fetch: fakeGitHub({}).fetch });
    expect(await run(["nope"], environment)).toBe(1);
    expect(err.join("\n")).toMatch(/unknown command 'nope'/);
  });

  it("prints its version", async () => {
    const { environment, out } = testEnvironment({ fetch: fakeGitHub({}).fetch });
    expect(await run(["--version"], environment)).toBe(0);
    expect(out).toEqual(["0.1.0"]);
  });
});

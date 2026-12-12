import { describe, expect, it } from "vitest";
import { resolveToken } from "../src/auth.ts";
import { LineageError } from "../src/errors.ts";

const noGh = () => Promise.reject(new Error("gh not found"));

describe("resolveToken", () => {
  it("prefers GH_TOKEN, as the GitHub CLI does", async () => {
    const token = await resolveToken({ GH_TOKEN: "a", GITHUB_TOKEN: "b" }, noGh);
    expect(token).toEqual({ value: "a", source: "GH_TOKEN" });
  });

  it("falls back to GITHUB_TOKEN", async () => {
    expect(await resolveToken({ GITHUB_TOKEN: " b \n" }, noGh)).toEqual({
      value: "b",
      source: "GITHUB_TOKEN",
    });
  });

  it("ignores empty variables and asks the GitHub CLI", async () => {
    const token = await resolveToken({ GH_TOKEN: "  ", GITHUB_TOKEN: "" }, () =>
      Promise.resolve("from-gh\n"),
    );
    expect(token).toEqual({ value: "from-gh", source: "gh" });
  });

  it("explains how to sign in when there is no token anywhere", async () => {
    await expect(resolveToken({}, noGh)).rejects.toThrow(LineageError);
    await expect(resolveToken({}, noGh)).rejects.toThrow(/gh auth login/);
  });

  it("treats a signed-out GitHub CLI that prints nothing as no token", async () => {
    await expect(resolveToken({}, () => Promise.resolve(""))).rejects.toThrow(LineageError);
  });
});

import { describe, expect, it } from "vitest";
import { globToRegExp } from "../src/glob.ts";
import { gitBlobSha } from "../src/hash.ts";

describe("globToRegExp", () => {
  it.each([
    ["shared/*Config.lua", "shared/UIConfig.lua", true],
    ["shared/*Config.lua", "shared/Config.lua", true],
    ["shared/*Config.lua", "shared/ui/UIConfig.lua", false],
    ["shared/*Config.lua", "shared/UIConfig.luau", false],
    ["**/*.lua", "a/b/c.lua", true],
    ["**/*.lua", "c.lua", true],
    ["a/**", "a/b/c", true],
    ["file?.txt", "file1.txt", true],
    ["file?.txt", "file10.txt", false],
    ["a.b(c)", "a.b(c)", true],
    ["a.b(c)", "axb(c)", false],
  ])("%s matches %s: %s", (glob, path, expected) => {
    expect(globToRegExp(glob).test(path)).toBe(expected);
  });
});

describe("gitBlobSha", () => {
  // the hashes `git hash-object` prints for the same content
  it("matches git for text", () => {
    expect(gitBlobSha("hello\n")).toBe("ce013625030ba8dba906f756967f9e9ca394464a");
  });

  it("matches git for an empty file", () => {
    expect(gitBlobSha("")).toBe("e69de29bb2d1d6434b8b29ae775ad8c2e48c5391");
  });

  it("hashes bytes, so line endings matter", () => {
    expect(gitBlobSha(new TextEncoder().encode("hello\n"))).toBe(gitBlobSha("hello\n"));
    expect(gitBlobSha("hello\r\n")).not.toBe(gitBlobSha("hello\n"));
  });
});

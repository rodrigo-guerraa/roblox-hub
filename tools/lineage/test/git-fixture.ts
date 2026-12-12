import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";

/**
 * A throwaway git repository for tests that run real git. Each commit is dated one day after the
 * last, from January `firstDay` 2026, so tests can order commits across repositories.
 */
export function gitFixture(firstDay = 1) {
  const folder = mkdtempSync(join(tmpdir(), "lineage-test-"));
  let day = firstDay - 1;
  const git = (...args: string[]) =>
    execFileSync("git", ["-C", folder, ...args], {
      encoding: "utf8",
      env: {
        ...process.env,
        GIT_AUTHOR_NAME: "Test",
        GIT_AUTHOR_EMAIL: "test@example.com",
        GIT_COMMITTER_NAME: "Test",
        GIT_COMMITTER_EMAIL: "test@example.com",
        GIT_AUTHOR_DATE: `2026-01-${String(day + 1).padStart(2, "0")}T12:00:00Z`,
        GIT_COMMITTER_DATE: `2026-01-${String(day + 1).padStart(2, "0")}T12:00:00Z`,
      },
    }).trim();
  git("init", "--quiet", "--initial-branch=main");
  git("config", "core.autocrlf", "false");
  // lineage runs git itself (to tag, for one), and CI machines have no identity of their own
  git("config", "user.name", "Test");
  git("config", "user.email", "test@example.com");

  return {
    folder,
    git,
    /** Writes files (null deletes one) and commits them on the next day; returns the commit. */
    commit(files: Record<string, string | null>, message = "change"): string {
      for (const [path, content] of Object.entries(files)) {
        const file = join(folder, path);
        if (content === null) {
          rmSync(file);
        } else {
          mkdirSync(dirname(file), { recursive: true });
          writeFileSync(file, content);
        }
      }
      git("add", "--all");
      git("commit", "--quiet", "--allow-empty", "-m", message);
      day++;
      return git("rev-parse", "HEAD");
    },
    remove() {
      rmSync(folder, { recursive: true, force: true });
    },
  };
}

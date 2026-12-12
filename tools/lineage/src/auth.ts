import { execFile } from "node:child_process";
import { promisify } from "node:util";
import { LineageError } from "./errors.ts";

export type TokenSource = "GH_TOKEN" | "GITHUB_TOKEN" | "gh";

export interface Token {
  value: string;
  source: TokenSource;
}

/** Prints the GitHub CLI's token for the signed-in account. Replaceable in tests. */
export type ReadGhToken = () => Promise<string>;

const execFileAsync = promisify(execFile);

export const readGhToken: ReadGhToken = async () => {
  const { stdout } = await execFileAsync("gh", ["auth", "token"], { windowsHide: true });
  return stdout;
};

/**
 * Finds a GitHub token the way the GitHub CLI does: GH_TOKEN, then GITHUB_TOKEN, then the account
 * signed in to `gh`. The token itself is never printed or written anywhere.
 */
export async function resolveToken(
  env: NodeJS.ProcessEnv = process.env,
  readGh: ReadGhToken = readGhToken,
): Promise<Token> {
  for (const name of ["GH_TOKEN", "GITHUB_TOKEN"] as const) {
    const value = env[name]?.trim();
    if (value) return { value, source: name };
  }

  let value = "";
  try {
    value = (await readGh()).trim();
  } catch {
    // gh is missing or signed out; both end in the same advice below
  }
  if (!value) {
    throw new LineageError(
      "No GitHub token found. Sign in with `gh auth login`, or set GH_TOKEN or GITHUB_TOKEN.",
    );
  }
  return { value, source: "gh" };
}

export function describeSource(source: TokenSource): string {
  return source === "gh" ? "GitHub CLI login" : `${source} environment variable`;
}

import { describeSource, type Token, type TokenSource } from "../auth.ts";
import { LineageError } from "../errors.ts";
import type { GitHub } from "../github.ts";

export interface WhoAmI {
  login: string;
  name: string | null;
  tokenSource: TokenSource;
  /** A classic token's scopes; null for fine-grained and app tokens, which don't report them. */
  scopes: string[] | null;
  rateLimit: { remaining: number; limit: number; resetsAt: string } | null;
}

/** Asks GitHub which account the token belongs to. */
export async function whoami(github: GitHub, token: Token): Promise<WhoAmI> {
  let response;
  try {
    response = await github.rest.users.getAuthenticated();
  } catch (error) {
    throw explain(error, token.source);
  }

  const { data, headers } = response;
  const scopes = headers["x-oauth-scopes"];
  const remaining = Number(headers["x-ratelimit-remaining"]);
  const limit = Number(headers["x-ratelimit-limit"]);
  const reset = Number(headers["x-ratelimit-reset"]);

  return {
    login: data.login,
    name: data.name,
    tokenSource: token.source,
    scopes:
      scopes === undefined
        ? null
        : scopes
            .split(",")
            .map((scope) => scope.trim())
            .filter(Boolean),
    rateLimit:
      Number.isFinite(remaining) && Number.isFinite(limit) && Number.isFinite(reset)
        ? { remaining, limit, resetsAt: new Date(reset * 1000).toISOString() }
        : null,
  };
}

export function formatWhoAmI(me: WhoAmI): string {
  const lines = [
    `Signed in to GitHub as ${me.login}${me.name ? ` (${me.name})` : ""}`,
    `Token:      ${describeSource(me.tokenSource)}`,
    `Scopes:     ${me.scopes === null ? "not reported (fine-grained or app token)" : me.scopes.join(", ") || "none"}`,
  ];
  if (me.rateLimit) {
    lines.push(
      `Rate limit: ${String(me.rateLimit.remaining)} of ${String(me.rateLimit.limit)} requests left, resets ${me.rateLimit.resetsAt}`,
    );
  }
  return lines.join("\n");
}

function explain(error: unknown, source: TokenSource): unknown {
  const status = (error as { status?: unknown }).status;
  if (status === 401) {
    return new LineageError(
      `GitHub rejected the token from the ${describeSource(source)}. Sign in again with \`gh auth login\`, or replace the token.`,
    );
  }
  if (status === 403) {
    return new LineageError(
      `The token from the ${describeSource(source)} can't read its own account. An Actions GITHUB_TOKEN can't; use a personal token or \`gh auth login\`.`,
    );
  }
  return error;
}

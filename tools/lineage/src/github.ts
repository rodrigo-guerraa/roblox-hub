import { Octokit } from "@octokit/rest";
import { retry } from "@octokit/plugin-retry";
import { throttling } from "@octokit/plugin-throttling";
import pkg from "../package.json" with { type: "json" };

const LineageOctokit = Octokit.plugin(retry, throttling);

export type GitHub = InstanceType<typeof LineageOctokit>;

export interface GitHubOptions {
  /** Replaces the network, so tests can answer requests themselves. */
  fetch?: typeof fetch;
  /** Called with a warning the person should see, such as waiting out a rate limit. */
  warn?: (message: string) => void;
  /** Also pass on Octokit's own request log (failed requests, deprecations). */
  debug?: boolean;
}

/** Waits out a rate limit this many times before giving up on a request. */
const RATE_LIMIT_RETRIES = 2;

export function createGitHub(token: string, options: GitHubOptions = {}): GitHub {
  const warn = options.warn ?? (() => undefined);
  const quiet = () => undefined;
  const debug = options.debug ? warn : quiet;
  return new LineageOctokit({
    auth: token,
    userAgent: `lineage/${pkg.version}`,
    request: options.fetch ? { fetch: options.fetch } : {},
    log: { debug, info: debug, warn: debug, error: debug },
    throttle: {
      onRateLimit: (retryAfter, request, _octokit, retryCount) => {
        if (retryCount >= RATE_LIMIT_RETRIES) return false;
        warn(
          `GitHub rate limit reached on ${request.method} ${request.url}; retrying in ${String(retryAfter)} s.`,
        );
        return true;
      },
      onSecondaryRateLimit: (retryAfter, request, _octokit, retryCount) => {
        if (retryCount >= 1) return false;
        warn(
          `GitHub asked to slow down on ${request.method} ${request.url}; retrying in ${String(retryAfter)} s.`,
        );
        return true;
      },
    },
  });
}

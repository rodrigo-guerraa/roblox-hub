import type { Environment } from "../src/program.ts";

export interface FakeResponse {
  status?: number;
  body?: unknown;
  headers?: Record<string, string>;
}

export interface Recorded {
  method: string;
  path: string;
  authorization: string | null;
  /** The JSON body sent, if any. */
  body: unknown;
}

/**
 * A stand-in for api.github.com: answers each "METHOD /path" from a table and records every
 * request, so tests run offline and without a token.
 */
export function fakeGitHub(routes: Record<string, FakeResponse>) {
  const requests: Recorded[] = [];
  const fetch: typeof globalThis.fetch = async (input, init) => {
    const request = new Request(input, init);
    const url = new URL(request.url);
    const key = `${request.method} ${url.pathname}`;
    const text = await request.text();
    requests.push({
      method: request.method,
      path: url.pathname,
      authorization: request.headers.get("authorization"),
      body: text ? (JSON.parse(text) as unknown) : undefined,
    });
    const route = routes[key] ?? { status: 404, body: { message: "Not Found" } };
    return new Response(JSON.stringify(route.body ?? {}), {
      status: route.status ?? 200,
      headers: { "content-type": "application/json", ...route.headers },
    });
  };
  return { fetch, requests };
}

/** An Environment that captures output, with no GitHub CLI unless a token is given for it. */
export function testEnvironment(options: {
  fetch: typeof globalThis.fetch;
  env?: NodeJS.ProcessEnv;
  ghToken?: string;
  /** The answer to every question; null means there is no terminal. */
  answer?: boolean | null;
}) {
  const questions: string[] = [];
  const out: string[] = [];
  const err: string[] = [];
  const environment: Environment = {
    env: options.env ?? {},
    readGhToken: () =>
      options.ghToken === undefined
        ? Promise.reject(new Error("gh: not signed in"))
        : Promise.resolve(`${options.ghToken}\n`),
    fetch: options.fetch,
    out: (text) => out.push(text),
    err: (text) => err.push(text),
    confirm: (question) => {
      questions.push(question);
      return Promise.resolve(options.answer ?? null);
    },
  };
  return { environment, out, err, questions };
}

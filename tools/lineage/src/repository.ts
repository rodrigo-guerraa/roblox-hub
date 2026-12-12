import { execFile } from "node:child_process";
import { existsSync } from "node:fs";
import { resolve } from "node:path";
import { promisify } from "node:util";
import type { Tree } from "./compare.ts";
import { LineageError } from "./errors.ts";
import type { GitHub } from "./github.ts";

/** A commit and when it was made, as an ISO 8601 UTC time (so dates compare as strings). */
export interface Commit {
  sha: string;
  date: string;
}

/** The read-only view of a repository that lineage needs, from GitHub or from a local clone. */
export interface Repository {
  /** How to name it to a person: `owner/name` or a folder. */
  readonly label: string;
  /** The commit the default branch (or the local checkout) points at. */
  head(): Promise<string>;
  /** The commits that branch has pointed at, newest first, following first parents. */
  history(): Promise<Commit[]>;
  /** When a file first appeared on that branch, or null if it never did. */
  addedAt(path: string): Promise<string | null>;
  /** Every file at a commit, with its blob hash. */
  tree(commit: string): Promise<Tree>;
  /** A text file's content at a commit, or null if there is no such file. */
  readText(commit: string, path: string): Promise<string | null>;
  /** The repository's GitHub name (`owner/name`), or null if it has none. */
  githubName(): Promise<string | null>;
}

const REPO = /^([A-Za-z0-9-]+)\/([A-Za-z0-9._-]+)$/;

/**
 * Opens what a person typed: an existing folder is a local clone, `owner/name` is a GitHub
 * repository. A folder wins when both could apply.
 */
export async function openRepository(
  where: string,
  github: () => Promise<GitHub>,
): Promise<Repository> {
  if (existsSync(where)) return new LocalRepository(resolve(where));
  const match = REPO.exec(where);
  if (match?.[1] && match[2]) return new GitHubRepository(await github(), match[1], match[2]);
  throw new LineageError(
    `"${where}" is neither a folder nor a GitHub repository written as owner/name.`,
  );
}

export class GitHubRepository implements Repository {
  readonly label: string;
  private readonly trees = new Map<string, Promise<Tree>>();
  private headCommit: Promise<string> | undefined;

  private readonly github: GitHub;
  private readonly owner: string;
  private readonly repo: string;

  constructor(github: GitHub, owner: string, repo: string) {
    this.github = github;
    this.owner = owner;
    this.repo = repo;
    this.label = `${owner}/${repo}`;
  }

  githubName(): Promise<string | null> {
    return Promise.resolve(this.label);
  }

  head(): Promise<string> {
    this.headCommit ??= this.request(async () => {
      const { data: repository } = await this.github.rest.repos.get({
        owner: this.owner,
        repo: this.repo,
      });
      const { data: branch } = await this.github.rest.repos.getBranch({
        owner: this.owner,
        repo: this.repo,
        branch: repository.default_branch,
      });
      return branch.commit.sha;
    });
    return this.headCommit;
  }

  async history(): Promise<Commit[]> {
    const head = await this.head();
    const parents = new Map<string, string | undefined>();
    const dates = new Map<string, string>();
    await this.request(async () => {
      const commits = this.github.paginate.iterator(this.github.rest.repos.listCommits, {
        owner: this.owner,
        repo: this.repo,
        sha: head,
        per_page: 100,
      });
      for await (const page of commits) {
        for (const commit of page.data) {
          parents.set(commit.sha, commit.parents[0]?.sha);
          dates.set(commit.sha, utc(commit.commit.committer?.date));
        }
      }
    });
    return firstParents(head, parents).map((sha) => ({ sha, date: dates.get(sha) ?? "" }));
  }

  async addedAt(path: string): Promise<string | null> {
    const head = await this.head();
    return this.request(async () => {
      const commits = await this.github.paginate(this.github.rest.repos.listCommits, {
        owner: this.owner,
        repo: this.repo,
        sha: head,
        path,
        per_page: 100,
      });
      const oldest = commits.at(-1);
      return oldest ? utc(oldest.commit.committer?.date) : null;
    });
  }

  tree(commit: string): Promise<Tree> {
    let tree = this.trees.get(commit);
    if (!tree) {
      tree = this.request(async () => {
        const { data } = await this.github.rest.git.getTree({
          owner: this.owner,
          repo: this.repo,
          tree_sha: commit,
          recursive: "1",
        });
        if (data.truncated) {
          throw new LineageError(`${this.label} is too large for GitHub to list in one request.`);
        }
        const files = new Map<string, string>();
        for (const entry of data.tree) {
          if (entry.type === "blob" && entry.path && entry.sha) files.set(entry.path, entry.sha);
        }
        return files;
      });
      this.trees.set(commit, tree);
    }
    return tree;
  }

  async readText(commit: string, path: string): Promise<string | null> {
    const sha = (await this.tree(commit)).get(path);
    if (sha === undefined) return null;
    return this.request(async () => {
      const { data } = await this.github.rest.git.getBlob({
        owner: this.owner,
        repo: this.repo,
        file_sha: sha,
      });
      return Buffer.from(data.content, "base64").toString("utf8");
    });
  }

  private async request<T>(call: () => Promise<T>): Promise<T> {
    try {
      return await call();
    } catch (error) {
      if ((error as { status?: unknown }).status === 404) {
        throw new LineageError(
          `GitHub has no repository ${this.label} that this token can read (or it is empty).`,
        );
      }
      throw error;
    }
  }
}

const execFileAsync = promisify(execFile);

export class LocalRepository implements Repository {
  readonly label: string;
  private readonly trees = new Map<string, Promise<Tree>>();

  readonly folder: string;

  constructor(folder: string) {
    this.folder = folder;
    this.label = folder;
  }

  head(): Promise<string> {
    return this.git("rev-parse", "HEAD").then((out) => out.trim());
  }

  async githubName(): Promise<string | null> {
    let url: string;
    try {
      url = (await this.git("remote", "get-url", "origin")).trim();
    } catch {
      return null;
    }
    return githubNameFromUrl(url);
  }

  async history(): Promise<Commit[]> {
    const out = await this.git("log", "--first-parent", "--format=%H %cI", "HEAD");
    return out
      .split("\n")
      .filter(Boolean)
      .map((line) => {
        const [sha = "", date] = line.split(" ");
        return { sha, date: utc(date) };
      });
  }

  async addedAt(path: string): Promise<string | null> {
    const out = await this.git("log", "--format=%cI", "HEAD", "--", path);
    const oldest = out.trim().split("\n").filter(Boolean).at(-1);
    return oldest ? utc(oldest) : null;
  }

  tree(commit: string): Promise<Tree> {
    let tree = this.trees.get(commit);
    if (!tree) {
      tree = this.git("ls-tree", "-r", "-z", commit).then((out) => {
        const files = new Map<string, string>();
        for (const line of out.split("\0")) {
          // "<mode> blob <sha>\t<path>"
          const match = /^\d+ blob ([0-9a-f]{40})\t(.+)$/.exec(line);
          if (match?.[1] && match[2]) files.set(match[2], match[1]);
        }
        return files;
      });
      this.trees.set(commit, tree);
    }
    return tree;
  }

  async readText(commit: string, path: string): Promise<string | null> {
    if (!(await this.tree(commit)).has(path)) return null;
    return this.git("show", `${commit}:${path}`);
  }

  private async git(...args: string[]): Promise<string> {
    try {
      const { stdout } = await execFileAsync("git", ["-C", this.folder, ...args], {
        maxBuffer: 256 * 1024 * 1024,
        windowsHide: true,
      });
      return stdout;
    } catch (error) {
      const output = (error as { stderr?: unknown }).stderr;
      const stderr = typeof output === "string" ? output.trim() : "";
      throw new LineageError(`git failed in ${this.folder}: ${stderr || (error as Error).message}`);
    }
  }
}

/** `owner/name` from a GitHub remote URL (HTTPS or SSH), or null for any other host. */
export function githubNameFromUrl(url: string): string | null {
  const match =
    /^(?:https:\/\/github\.com\/|git@github\.com:|ssh:\/\/git@github\.com\/)([A-Za-z0-9-]+)\/([A-Za-z0-9._-]+?)(?:\.git)?\/?$/.exec(
      url,
    );
  return match?.[1] && match[2] ? `${match[1]}/${match[2]}` : null;
}

function utc(date: string | undefined): string {
  return date ? new Date(date).toISOString() : "";
}

/** Walks first parents from `head` through a commit-to-first-parent map. */
export function firstParents(
  head: string,
  parents: ReadonlyMap<string, string | undefined>,
): string[] {
  const chain: string[] = [];
  for (
    let commit: string | undefined = head;
    commit && parents.has(commit);
    commit = parents.get(commit)
  ) {
    chain.push(commit);
  }
  return chain;
}

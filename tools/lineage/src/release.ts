import type { Tree } from "./compare.ts";
import { CONFIG_FILE, parseConfig, type ReleaseConfig, type Watch } from "./config.ts";
import { LineageError } from "./errors.ts";
import { globToRegExp, matchesAny } from "./glob.ts";
import { MANIFEST_FILE, parseManifest, type Manifest } from "./manifest.ts";
import type { Commit, Repository, Tag } from "./repository.ts";

export interface Version {
  major: number;
  minor: number;
  patch: number;
}

const TAG = /^v(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/;

/** A release tag's version (`v1.2.3`), or null for any other tag. */
export function parseVersion(text: string): Version | null {
  const match = TAG.exec(text.startsWith("v") ? text : `v${text}`);
  if (!match) return null;
  return { major: Number(match[1]), minor: Number(match[2]), patch: Number(match[3]) };
}

export function formatVersion(version: Version): string {
  return `${String(version.major)}.${String(version.minor)}.${String(version.patch)}`;
}

export function compareVersions(a: Version, b: Version): number {
  return a.major - b.major || a.minor - b.minor || a.patch - b.patch;
}

export type Bump = "major" | "minor" | "patch";

export function bump(version: Version, kind: Bump): Version {
  if (kind === "major") return { major: version.major + 1, minor: 0, patch: 0 };
  if (kind === "minor") return { major: version.major, minor: version.minor + 1, patch: 0 };
  return { ...version, patch: version.patch + 1 };
}

/** A watched value at both ends of a release. */
export interface WatchChange {
  name: string;
  major: boolean;
  before: string[];
  after: string[];
}

/** A copied unit whose record changed between the two releases. */
export interface UnitChange {
  id: string;
  before: { version: string | null; commit: string } | null;
  after: { version: string | null; commit: string } | null;
}

export interface ReleasePlan {
  commit: string;
  previous: { tag: string; version: string; commit: string } | null;
  version: string;
  tag: string;
  /** Why this version: the bump and what caused it, or that it was chosen or is the first. */
  reason: string;
  commits: Commit[];
  watches: WatchChange[];
  units: UnitChange[];
  /** Files new since the previous release that count as features. */
  features: string[];
  notes: string;
}

/** The first release of something that has been out for a while. */
const FIRST_VERSION: Version = { major: 1, minor: 0, patch: 0 };

/**
 * Works out the next release of a repository at a commit: the version (major when a watched value
 * marked major changed, minor when a feature file appeared, patch otherwise) and the notes.
 */
export async function planRelease(
  repository: Repository,
  options: { commit?: string | undefined; version?: string | undefined } = {},
): Promise<ReleasePlan> {
  const history = await repository.history();
  const commit = options.commit ? resolveCommit(history, options.commit) : history[0]?.sha;
  if (commit === undefined) throw new LineageError(`${repository.label} has no commits.`);
  const at = history.findIndex((c) => c.sha === commit);

  const previous = previousRelease(history, at, await repository.tags());
  if (previous?.commit === commit) {
    throw new LineageError(`${commit.slice(0, 7)} is already released as ${previous.tag}.`);
  }
  const before = previous ? history.findIndex((c) => c.sha === previous.commit) : history.length;
  const commits = history.slice(at, before);

  const settings = await releaseConfig(repository, commit);
  const [treeNow, treeThen] = await Promise.all([
    repository.tree(commit),
    previous ? repository.tree(previous.commit) : Promise.resolve<Tree>(new Map()),
  ]);
  const watches = await Promise.all(
    settings.watch.map(async (watch) => ({
      name: watch.name,
      major: watch.major,
      before: previous ? await readWatch(repository, previous.commit, treeThen, watch) : [],
      after: await readWatch(repository, commit, treeNow, watch),
    })),
  );
  const featureGlobs = settings.features.map(globToRegExp);
  // with nothing to compare against, every file would be new: list none
  const features = previous
    ? [...treeNow.keys()]
        .filter((path) => !treeThen.has(path) && matchesAny(path, featureGlobs))
        .sort()
    : [];
  const units = diffUnits(
    previous ? await readManifest(repository, previous.commit) : null,
    await readManifest(repository, commit),
  );

  let version: Version;
  let reason: string;
  const changedMajor = watches.filter((w) => w.major && changed(w));
  if (options.version !== undefined) {
    const chosen = parseVersion(options.version);
    if (!chosen) throw new LineageError(`"${options.version}" is not a version like 1.2.3.`);
    if (previous && compareVersions(chosen, previous.parsed) <= 0) {
      throw new LineageError(`${options.version} is not after the last release, ${previous.tag}.`);
    }
    version = chosen;
    reason = "chosen";
  } else if (!previous) {
    version = FIRST_VERSION;
    reason = "the first release";
  } else if (changedMajor.length > 0) {
    version = bump(previous.parsed, "major");
    reason = `major: ${changedMajor.map((w) => w.name).join(", ")} changed`;
  } else if (features.length > 0) {
    version = bump(previous.parsed, "minor");
    reason = `minor: ${plural(features.length, "new file")}`;
  } else {
    version = bump(previous.parsed, "patch");
    reason = "patch: no watched value changed and no new files";
  }

  const plan: Omit<ReleasePlan, "notes"> = {
    commit,
    previous: previous
      ? { tag: previous.tag, version: formatVersion(previous.parsed), commit: previous.commit }
      : null,
    version: formatVersion(version),
    tag: `v${formatVersion(version)}`,
    reason,
    commits,
    watches,
    units,
    features,
  };
  return { ...plan, notes: releaseNotes(plan) };
}

function resolveCommit(history: readonly Commit[], wanted: string): string {
  const matches = history.filter((c) => c.sha.startsWith(wanted.toLowerCase()));
  if (wanted.length < 4 || matches.length !== 1 || !matches[0]) {
    throw new LineageError(
      `${wanted} is not ${matches.length > 1 ? "a unique" : "a"} commit of the default branch.`,
    );
  }
  return matches[0].sha;
}

/** The newest release tag on the history at or before `at`, the highest version on a tie. */
function previousRelease(history: readonly Commit[], at: number, tags: readonly Tag[]) {
  const position = new Map(history.map((c, i) => [c.sha, i]));
  let best: { tag: string; commit: string; parsed: Version; index: number } | undefined;
  for (const tag of tags) {
    const parsed = parseVersion(tag.name);
    const index = position.get(tag.commit);
    if (!parsed || !tag.name.startsWith("v") || index === undefined || index < at) continue;
    if (
      !best ||
      index < best.index ||
      (index === best.index && compareVersions(parsed, best.parsed) > 0)
    ) {
      best = { tag: tag.name, commit: tag.commit, parsed, index };
    }
  }
  return best;
}

async function releaseConfig(repository: Repository, commit: string): Promise<ReleaseConfig> {
  const text = await repository.readText(commit, CONFIG_FILE);
  return text === null
    ? { watch: [], features: ["**"] }
    : parseConfig(text, `${repository.label}: ${CONFIG_FILE}`).release;
}

async function readWatch(
  repository: Repository,
  commit: string,
  tree: Tree,
  watch: Watch,
): Promise<string[]> {
  const files = globToRegExp(watch.files);
  const pattern = new RegExp(watch.pattern, "g");
  const values: string[] = [];
  for (const path of [...tree.keys()].filter((p) => files.test(p)).sort()) {
    const text = (await repository.readText(commit, path)) ?? "";
    for (const match of text.matchAll(pattern)) {
      if (match[1] !== undefined) values.push(match[1]);
    }
  }
  return values;
}

async function readManifest(repository: Repository, commit: string): Promise<Manifest | null> {
  const text = await repository.readText(commit, MANIFEST_FILE);
  return text === null ? null : parseManifest(text, `${repository.label}: ${MANIFEST_FILE}`);
}

export function diffUnits(before: Manifest | null, after: Manifest | null): UnitChange[] {
  const ids = new Set([...Object.keys(before?.units ?? {}), ...Object.keys(after?.units ?? {})]);
  const changes: UnitChange[] = [];
  for (const id of [...ids].sort()) {
    const was = before?.units[id];
    const now = after?.units[id];
    if (was?.commit === now?.commit) continue;
    changes.push({
      id,
      before: was ? { version: was.version, commit: was.commit } : null,
      after: now ? { version: now.version, commit: now.commit } : null,
    });
  }
  return changes;
}

function changed(watch: WatchChange): boolean {
  const sorted = (values: string[]) => JSON.stringify([...values].sort());
  return sorted(watch.before) !== sorted(watch.after);
}

function plural(count: number, noun: string): string {
  return `${String(count)} ${noun}${count === 1 ? "" : "s"}`;
}

/**
 * A merge's own description, without git's "Merge branch 'x': " in front; other subjects as they are.
 * GitHub's "Merge pull request #1 from x" has no description in the subject, so it stays.
 */
export function readableSubject(subject: string): string {
  const match = /^Merge (?:remote-tracking )?branch '[^']*'(?: into \S+)?: (.+)$/.exec(subject);
  return match?.[1] ?? subject;
}

/** Notes list at most this many commits, newest first. */
const MAX_COMMITS = 50;
/** And at most this many new files, and values of one watch. */
const MAX_FILES = 30;
const MAX_VALUES = 20;

const short = (sha: string) => sha.slice(0, 7);
const at = (unit: { version: string | null; commit: string }) =>
  unit.version ? `${unit.version} (${short(unit.commit)})` : short(unit.commit);

/** Each value once, in order, with "×n" where it repeats; long lists are cut short. */
function list(values: readonly string[]): string {
  const counts = new Map<string, number>();
  for (const value of values) counts.set(value, (counts.get(value) ?? 0) + 1);
  const shown = [...counts]
    .slice(0, MAX_VALUES)
    .map(([value, n]) => (n > 1 ? `${value} ×${String(n)}` : value));
  if (counts.size > MAX_VALUES) shown.push(`and ${String(counts.size - MAX_VALUES)} more`);
  return shown.join(", ");
}

/** What left one list and joined the other, counting repeats. */
function difference(from: readonly string[], to: readonly string[]): string[] {
  const left = [...to];
  return from.filter((value) => {
    const i = left.indexOf(value);
    if (i === -1) return true;
    left.splice(i, 1);
    return false;
  });
}

function describeWatch(watch: WatchChange): string {
  if (watch.before.length <= 1 && watch.after.length <= 1) {
    return `${watch.before[0] ?? "none"} → ${watch.after[0] ?? "none"}`;
  }
  const added = difference(watch.after, watch.before);
  const removed = difference(watch.before, watch.after);
  return [
    added.length > 0 ? `added ${list(added)}` : "",
    removed.length > 0 ? `removed ${list(removed)}` : "",
  ]
    .filter(Boolean)
    .join("; ");
}

export function releaseNotes(plan: Omit<ReleasePlan, "notes">): string {
  const lines: string[] = [];
  const since = plan.previous ? `since ${plan.previous.tag}` : "";

  const changedWatches = plan.previous ? plan.watches.filter(changed) : [];
  const major = changedWatches.filter((w) => w.major);
  lines.push("### Rolling back");
  if (!plan.previous) {
    lines.push(
      "",
      "This is the first release lineage records, so there is nothing to compare it with.",
    );
  } else if (major.length > 0) {
    lines.push(
      "",
      `Republishing ${plan.previous.tag} does **not** undo this release: ${major
        .map((w) => w.name)
        .join(" and ")} changed, and older code can't read what this version writes.`,
    );
  } else {
    lines.push("", `Republishing ${plan.previous.tag} rolls this release back.`);
  }
  if (changedWatches.length > 0) {
    lines.push("");
    for (const watch of changedWatches) {
      lines.push(`- **${watch.name}**: ${describeWatch(watch)}`);
    }
  }
  if (!plan.previous) {
    const current = plan.watches.filter((w) => w.after.length > 0);
    if (current.length > 0) lines.push("");
    for (const watch of current) lines.push(`- **${watch.name}**: ${list(watch.after)}`);
  }

  if (plan.units.length > 0) {
    lines.push("", `### Copied code ${since}`.trimEnd(), "");
    for (const unit of plan.units) {
      if (unit.before && unit.after) {
        lines.push(`- \`${unit.id}\`: ${at(unit.before)} → ${at(unit.after)}`);
      } else if (unit.after) {
        lines.push(`- \`${unit.id}\`: now recorded, at ${at(unit.after)}`);
      } else if (unit.before) {
        lines.push(`- \`${unit.id}\`: no longer recorded (was at ${at(unit.before)})`);
      }
    }
  }

  if (plan.features.length > 0) {
    lines.push("", "### New files", "");
    for (const path of plan.features.slice(0, MAX_FILES)) lines.push(`- \`${path}\``);
    if (plan.features.length > MAX_FILES) {
      lines.push(`- …and ${plural(plan.features.length - MAX_FILES, "more file")}`);
    }
  }

  lines.push("", `### Commits ${since}`.trimEnd(), "");
  for (const commit of plan.commits.slice(0, MAX_COMMITS)) {
    lines.push(`- ${readableSubject(commit.subject)} (${short(commit.sha)})`);
  }
  if (plan.commits.length > MAX_COMMITS) {
    lines.push(`- …and ${plural(plan.commits.length - MAX_COMMITS, "earlier commit")}`);
  }
  return lines.join("\n");
}

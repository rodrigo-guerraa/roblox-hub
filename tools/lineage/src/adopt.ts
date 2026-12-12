import type { Tree } from "./compare.ts";
import type { Layout } from "./config.ts";
import type { CopiedFile, CopiedUnit, Manifest } from "./manifest.ts";
import type { Repository } from "./repository.ts";

/** The source at one commit of its history. */
export interface Snapshot {
  sha: string;
  date: string;
  tree: Tree;
}

/** A unit's copyable files at one commit: path in the copy to the file in the source. */
type UnitFiles = Map<string, { from: string; blob: string }>;

export interface Reconstruction {
  found: Record<string, Found>;
  /**
   * Units the copy has files for at the right paths, none of which ever matched the source: the copy
   * wrote its own, or the source took them from the copy. Not recorded.
   */
  unmatched: string[];
}

export interface Found {
  commit: string;
  files: Record<string, CopiedFile>;
  /** How many recorded files matched the chosen commit exactly. */
  exact: number;
}

/** Every unit at every commit, keyed by the paths its files land at in a copy. */
function unitsByCommit(history: readonly Snapshot[], layout: Layout) {
  return history.map(({ sha, date, tree }) => {
    const units = new Map<string, UnitFiles>();
    for (const unit of layout.units(tree.keys())) {
      const files: UnitFiles = new Map();
      for (const [from, blob] of tree) {
        const path = layout.destination(unit, from);
        if (path !== null) files.set(path, { from, blob });
      }
      units.set(unit.id, files);
    }
    return { sha, date, units };
  });
}

/** The paths in the copy that any unit, at any commit, would have put there. */
export function candidatePaths(history: readonly Snapshot[], copy: Tree, layout: Layout): string[] {
  const paths = new Set<string>();
  for (const { units } of unitsByCommit(history, layout)) {
    for (const files of units.values()) {
      for (const path of files.keys()) if (copy.has(path)) paths.add(path);
    }
  }
  return [...paths].sort();
}

/**
 * Works out what a copy took from its source when nothing was recorded at the time.
 *
 * For each unit the copy has files of, it scores every source commit by how many of those files
 * match it exactly. Among the best-scoring commits it picks the newest one made before the copy
 * first had the unit's files (`addedAt`), or the newest of all when none is that old. Files that
 * match no commit are recorded at the pick and marked estimated: the copy edited them. A unit none
 * of whose files ever matched is left out, since nothing shows it was copied at all.
 *
 * `history` is newest first. Units and paths come from today's layout applied to every commit, so
 * a file that moved inside the source is still found.
 */
export function reconstruct(
  history: readonly Snapshot[],
  copy: Tree,
  layout: Layout,
  addedAt: ReadonlyMap<string, string> = new Map(),
): Reconstruction {
  const snapshots = unitsByCommit(history, layout);
  const ids = new Set(snapshots.flatMap(({ units }) => [...units.keys()]));
  const result: Reconstruction = { found: {}, unmatched: [] };

  for (const id of [...ids].sort((a, b) => a.localeCompare(b))) {
    const scored = snapshots.flatMap(({ sha, date, units }) => {
      const files = units.get(id);
      if (!files) return [];
      let score = 0;
      const present: string[] = [];
      for (const [path, file] of files) {
        const blob = copy.get(path);
        if (blob === undefined) continue;
        present.push(path);
        if (blob === file.blob) score++;
      }
      return present.length > 0 ? [{ sha, date, files, score, present }] : [];
    });
    if (scored.length === 0) continue;

    const top = Math.max(...scored.map((s) => s.score));
    if (top === 0) {
      result.unmatched.push(id);
      continue;
    }
    const tied = scored.filter((s) => s.score === top);
    const copiedAt = earliest(tied.flatMap((s) => s.present).map((path) => addedAt.get(path)));
    const best =
      (copiedAt === undefined ? undefined : tied.find((s) => s.date <= copiedAt)) ?? tied[0];
    if (!best) continue;

    const files: Record<string, CopiedFile> = {};
    for (const path of best.present) {
      const file = best.files.get(path);
      if (!file) continue;
      files[path] = {
        from: file.from,
        blob: file.blob,
        ...(copy.get(path) === file.blob ? {} : { estimated: true as const }),
      };
    }
    result.found[id] = { commit: best.sha, files, exact: best.score };
  }
  return result;
}

function earliest(dates: (string | undefined)[]): string | undefined {
  return dates.filter((d) => d !== undefined).sort()[0];
}

/** The source's release at a commit, from its `VERSION` file, or null before it had one. */
export async function versionAt(source: Repository, commit: string): Promise<string | null> {
  const version = (await source.readText(commit, "VERSION"))?.trim();
  return version && /^\d+\.\d+\.\d+$/.test(version) ? version : null;
}

export interface Adoption {
  manifest: Manifest;
  /** How many of each unit's files matched a source commit exactly. */
  exact: Record<string, number>;
  /** Units left out because none of their files ever matched the source. */
  unmatched: string[];
  /** The copy's commit the record describes. */
  copyCommit: string;
}

/** Builds a lineage.json for a copy that has none, from the source's whole history. */
export async function adopt(
  source: Repository,
  sourceName: string,
  copy: Repository,
  layout: Layout,
): Promise<Adoption> {
  const commits = await source.history();
  const snapshots = await Promise.all(
    commits.map(async (commit) => ({ ...commit, tree: await source.tree(commit.sha) })),
  );
  const copyCommit = await copy.head();
  const copyTree = await copy.tree(copyCommit);

  const paths = candidatePaths(snapshots, copyTree, layout);
  const addedAt = new Map<string, string>();
  await Promise.all(
    paths.map(async (path) => {
      const date = await copy.addedAt(path);
      if (date) addedAt.set(path, date);
    }),
  );

  const { found, unmatched } = reconstruct(snapshots, copyTree, layout, addedAt);
  const units: Record<string, CopiedUnit> = {};
  const exact: Record<string, number> = {};
  for (const [id, unit] of Object.entries(found)) {
    units[id] = {
      version: await versionAt(source, unit.commit),
      commit: unit.commit,
      files: unit.files,
    };
    exact[id] = unit.exact;
  }
  return { manifest: { lineage: 1, source: sourceName, units }, exact, unmatched, copyCommit };
}

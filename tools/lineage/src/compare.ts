import type { Layout } from "./config.ts";
import type { Manifest } from "./manifest.ts";

/** A repository's files at one commit: path to git blob hash. */
export type Tree = ReadonlyMap<string, string>;

/**
 * Where one copied file stands, from comparing it as copied, as the source has it now, and as the
 * copy has it now.
 */
export type FileState =
  /** Neither side changed it, or both made the same change. */
  | "current"
  /** The source changed it and the copy didn't: safe to copy the new version in. */
  | "behind"
  /** The copy changed it and the source didn't: maybe worth bringing back to the source. */
  | "edited"
  /** The copy changed a file it is meant to change, such as settings. Nothing to do. */
  | "configured"
  /** Both changed it differently: a person has to merge. */
  | "diverged"
  /** The copy deleted it. */
  | "removed"
  /** The source deleted or moved it. */
  | "retired"
  /** The source added it to a unit after the copy was made. */
  | "added";

/** Most pressing first; a unit takes the state of its most pressing file. */
export const STATE_ORDER: readonly FileState[] = [
  "diverged",
  "behind",
  "added",
  "retired",
  "edited",
  "removed",
  "configured",
  "current",
];

export interface FileComparison {
  /** The file's path in the copy. */
  path: string;
  /** The file's path in the source. */
  from: string;
  state: FileState;
  /** The copy point was estimated, so `edited` and `diverged` may be overstated. */
  estimated: boolean;
}

export interface UnitComparison {
  id: string;
  version: string | null;
  commit: string;
  state: FileState;
  files: FileComparison[];
}

export function compareFile(
  copied: string,
  source: string | undefined,
  copy: string | undefined,
  configured: boolean,
): FileState {
  if (copy === undefined) return "removed";
  if (source === undefined) return "retired";
  if (source === copy) return "current";
  const sourceMoved = source !== copied;
  const copyMoved = copy !== copied;
  if (sourceMoved && copyMoved) return "diverged";
  if (sourceMoved) return "behind";
  return configured ? "configured" : "edited";
}

function mostPressing(states: Iterable<FileState>): FileState {
  let best = STATE_ORDER.length - 1;
  for (const state of states) best = Math.min(best, STATE_ORDER.indexOf(state));
  return STATE_ORDER[best] ?? "current";
}

/**
 * Compares every unit a manifest records against the source and the copy as they are now.
 * `sourceAt` holds the source's tree at each recorded commit, when known: with it, a source file
 * the copy never recorded is `added` only if it is newer than the copy, not one the copy skipped.
 */
export function compareCopy(
  manifest: Manifest,
  layout: Layout,
  source: Tree,
  copy: Tree,
  sourceAt: ReadonlyMap<string, Tree> = new Map(),
): UnitComparison[] {
  const sourceUnits = new Map(layout.units(source.keys()).map((unit) => [unit.id, unit]));

  return Object.entries(manifest.units)
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([id, record]) => {
      const unit = sourceUnits.get(id);
      const files: FileComparison[] = Object.entries(record.files).map(([path, file]) => ({
        path,
        from: file.from,
        state: compareFile(
          file.blob,
          source.get(file.from),
          copy.get(path),
          unit !== undefined && layout.isConfigured(unit, file.from),
        ),
        estimated: file.estimated === true,
      }));

      if (unit) {
        const recorded = new Set(Object.values(record.files).map((file) => file.from));
        const then = sourceAt.get(record.commit);
        for (const from of source.keys()) {
          if (recorded.has(from) || then?.has(from)) continue;
          const path = layout.destination(unit, from);
          if (path !== null) files.push({ path, from, state: "added", estimated: false });
        }
      }

      files.sort((a, b) => a.path.localeCompare(b.path));
      return {
        id,
        version: record.version,
        commit: record.commit,
        state: mostPressing(files.map((file) => file.state)),
        files,
      };
    });
}

import { readFile } from "node:fs/promises";
import { compareCopy, type Tree, type UnitComparison } from "../compare.ts";
import { CONFIG_FILE, parseConfig, sourceLayout, type Layout } from "../config.ts";
import { LineageError } from "../errors.ts";
import { MANIFEST_FILE, parseManifest, type Manifest } from "../manifest.ts";
import type { Repository } from "../repository.ts";

/** Reads the source's lineage.config.json at a commit. */
export async function loadLayout(source: Repository, commit: string): Promise<Layout> {
  const text = await source.readText(commit, CONFIG_FILE);
  if (text === null) {
    throw new LineageError(
      `${source.label} has no ${CONFIG_FILE} at its root, so lineage can't tell what a copy takes from it.`,
    );
  }
  return sourceLayout(parseConfig(text, `${source.label}: ${CONFIG_FILE}`), source.label);
}

/** Reads a copy's record from a file, or from the copy's latest commit. */
export async function loadManifest(copy: Repository, file?: string): Promise<Manifest> {
  if (file !== undefined) return parseManifest(await readFile(file, "utf8"), file);
  const text = await copy.readText(await copy.head(), MANIFEST_FILE);
  if (text === null) {
    throw new LineageError(
      `${copy.label} has no committed ${MANIFEST_FILE}. Create one with \`lineage adopt\`, then commit it.`,
    );
  }
  return parseManifest(text, `${copy.label}: ${MANIFEST_FILE}`);
}

/** Compares a copy with its source as both are now. */
export async function status(
  copy: Repository,
  source: Repository,
  manifest: Manifest,
): Promise<UnitComparison[]> {
  const [sourceHead, copyHead] = await Promise.all([source.head(), copy.head()]);
  const [layout, sourceTree, copyTree] = await Promise.all([
    loadLayout(source, sourceHead),
    source.tree(sourceHead),
    copy.tree(copyHead),
  ]);

  const sourceAt = new Map<string, Tree>();
  const commits = new Set(Object.values(manifest.units).map((unit) => unit.commit));
  await Promise.all(
    [...commits].map(async (commit) => {
      try {
        sourceAt.set(commit, await source.tree(commit));
      } catch {
        // a commit the source no longer has (rewritten history): fall back to listing every new file
      }
    }),
  );
  return compareCopy(manifest, layout, sourceTree, copyTree, sourceAt);
}

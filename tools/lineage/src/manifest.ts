import { LineageError } from "./errors.ts";
import { expectObject, expectSha, expectString, onlyKeys } from "./validate.ts";

/** The record a copy keeps at its root: what it copied, from where, and at which point. */
export const MANIFEST_FILE = "lineage.json";

export interface CopiedFile {
  /** The file's path in the source repository. */
  from: string;
  /** The git blob hash of the file as it was copied. */
  blob: string;
  /** True when the copy point was worked out after the fact and couldn't be matched exactly. */
  estimated?: true;
}

export interface CopiedUnit {
  /** The source's release the unit came from (its `VERSION`), when it had one. */
  version: string | null;
  /** The source commit the unit was copied at. */
  commit: string;
  /** Copied files, by their path in the copy. */
  files: Record<string, CopiedFile>;
}

export interface Manifest {
  lineage: 1;
  /** The source repository, as `owner/name`. */
  source: string;
  /** Copied units, by id (e.g. `core/data`). */
  units: Record<string, CopiedUnit>;
}

const VERSION = /^\d+\.\d+\.\d+$/;
const REPO = /^[A-Za-z0-9-]+\/[A-Za-z0-9._-]+$/;

export function parseManifest(text: string, origin = MANIFEST_FILE): Manifest {
  let raw: unknown;
  try {
    raw = JSON.parse(text);
  } catch (error) {
    throw new LineageError(`${origin} is not valid JSON: ${(error as Error).message}`);
  }
  const at = (path: string) => `${origin}: ${path}`;
  const root = expectObject(raw, at("top level"));
  onlyKeys(root, ["lineage", "source", "units"], at("top level"));
  if (root.lineage !== 1) throw new LineageError(`${at("lineage")} must be 1`);

  const source = expectString(root.source, at("source"));
  if (!REPO.test(source)) throw new LineageError(`${at("source")} must look like "owner/name"`);

  const units: Record<string, CopiedUnit> = {};
  for (const [id, value] of Object.entries(expectObject(root.units, at("units")))) {
    const where = at(`units["${id}"]`);
    const unit = expectObject(value, where);
    onlyKeys(unit, ["version", "commit", "files"], where);
    const version = unit.version === null ? null : expectString(unit.version, `${where}.version`);
    if (version !== null && !VERSION.test(version)) {
      throw new LineageError(`${where}.version must be MAJOR.MINOR.PATCH or null`);
    }
    const files: Record<string, CopiedFile> = {};
    for (const [path, fileValue] of Object.entries(expectObject(unit.files, `${where}.files`))) {
      const fileWhere = `${where}.files["${path}"]`;
      const file = expectObject(fileValue, fileWhere);
      onlyKeys(file, ["from", "blob", "estimated"], fileWhere);
      if (file.estimated !== undefined && file.estimated !== true) {
        throw new LineageError(`${fileWhere}.estimated must be true or left out`);
      }
      files[path] = {
        from: expectString(file.from, `${fileWhere}.from`),
        blob: expectSha(file.blob, `${fileWhere}.blob`),
        ...(file.estimated ? { estimated: true as const } : {}),
      };
    }
    units[id] = { version, commit: expectSha(unit.commit, `${where}.commit`), files };
  }
  return { lineage: 1, source, units };
}

/** Writes a manifest with sorted keys and a trailing newline, so diffs of it stay small. */
export function formatManifest(manifest: Manifest): string {
  const sortKeys = (value: unknown): unknown =>
    typeof value === "object" && value !== null && !Array.isArray(value)
      ? Object.fromEntries(
          Object.keys(value)
            .sort()
            .map((key) => [key, sortKeys((value as Record<string, unknown>)[key])]),
        )
      : value;
  const { lineage, source, units } = manifest;
  return `${JSON.stringify({ lineage, source, units: sortKeys(units) }, null, 2)}\n`;
}

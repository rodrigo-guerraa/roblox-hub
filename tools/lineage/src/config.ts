import { LineageError } from "./errors.ts";
import { globToRegExp, matchesAny } from "./glob.ts";
import { expectArray, expectObject, expectString, onlyKeys } from "./validate.ts";

/**
 * The file a repository keeps at its root to configure lineage: as a source, how its code lands in
 * a copy; as something released, what its release notes must watch.
 */
export const CONFIG_FILE = "lineage.config.json";

/** How a source's code lands in a copy. */
export interface LayoutConfig {
  /** Where copyable units live, e.g. `systems/*\/*`: each matching folder is one unit. */
  units: string;
  /** Where a unit's files land in a copy, by folder prefix inside the unit. Unmapped files are not copied. */
  map: { from: string; to: string }[];
  /** Files inside a unit that copies are expected to edit, such as settings. */
  configured: string[];
}

/** A value `release` reads from the repository at both ends of a release and reports if it changed. */
export interface Watch {
  /** What to call it in the notes, e.g. "Save version". */
  name: string;
  /** Which files to read, as a glob from the repository root. */
  files: string;
  /** A regular expression whose first group is the value; every match in every file counts. */
  pattern: string;
  /** A change makes the release a major one (it can't be rolled back by publishing older code). */
  major: boolean;
}

export interface ReleaseConfig {
  watch: Watch[];
  /** Files whose appearance makes a release a minor one rather than a patch, as globs. */
  features: string[];
}

export interface ConfigFile extends Partial<LayoutConfig> {
  lineage: 1;
  release: ReleaseConfig;
}

export interface Unit {
  /** The unit's folder relative to `units`' fixed prefix, e.g. `core/data`. */
  id: string;
  /** The unit's folder in the source repository, e.g. `systems/core/data`. */
  root: string;
}

/** A source repository's layout rules, ready to apply to paths. */
export interface Layout {
  /** Groups the source's files into units; files outside any unit are left out. */
  units(sourcePaths: Iterable<string>): Unit[];
  /** Where a source file lands in a copy, or null if it isn't copied. */
  destination(unit: Unit, sourcePath: string): string | null;
  /** Whether a source file is one copies are expected to edit. */
  isConfigured(unit: Unit, sourcePath: string): boolean;
}

export function parseConfig(text: string, origin = CONFIG_FILE): ConfigFile {
  let raw: unknown;
  try {
    raw = JSON.parse(text);
  } catch (error) {
    throw new LineageError(`${origin} is not valid JSON: ${(error as Error).message}`);
  }
  const at = (path: string) => `${origin}: ${path}`;
  const root = expectObject(raw, at("top level"));
  onlyKeys(root, ["lineage", "units", "map", "configured", "release"], at("top level"));
  if (root.lineage !== 1) throw new LineageError(`${at("lineage")} must be 1`);
  const release = parseRelease(root.release, at);
  if (root.units === undefined && root.map === undefined) return { lineage: 1, release };

  const units = expectString(root.units, at("units"));
  const parts = units.split("/");
  if (
    !parts.includes("*") ||
    !parts.every((part) => part === "*" || (part && !/[*?]/.test(part)))
  ) {
    throw new LineageError(
      `${at("units")} must be folder names and single * segments, e.g. "systems/*/*"`,
    );
  }
  const map = expectArray(root.map, at("map")).map((entry, i) => {
    const rule = expectObject(entry, at(`map[${String(i)}]`));
    onlyKeys(rule, ["from", "to"], at(`map[${String(i)}]`));
    return {
      from: folder(
        expectString(rule.from, at(`map[${String(i)}].from`)),
        at(`map[${String(i)}].from`),
      ),
      to: folder(expectString(rule.to, at(`map[${String(i)}].to`)), at(`map[${String(i)}].to`)),
    };
  });
  const configured = expectArray(root.configured ?? [], at("configured")).map((glob, i) =>
    expectString(glob, at(`configured[${String(i)}]`)),
  );
  return { lineage: 1, units, map, configured, release };
}

/** Without settings, any new file counts as a feature and nothing is watched. */
const DEFAULT_FEATURES = ["**"];

function parseRelease(value: unknown, at: (path: string) => string): ReleaseConfig {
  if (value === undefined) return { watch: [], features: DEFAULT_FEATURES };
  const release = expectObject(value, at("release"));
  onlyKeys(release, ["watch", "features"], at("release"));
  const features = expectArray(release.features ?? DEFAULT_FEATURES, at("release.features")).map(
    (glob, i) => expectString(glob, at(`release.features[${String(i)}]`)),
  );
  const watch = expectArray(release.watch ?? [], at("release.watch")).map((entry, i) => {
    const where = at(`release.watch[${String(i)}]`);
    const raw = expectObject(entry, where);
    onlyKeys(raw, ["name", "files", "pattern", "major"], where);
    const pattern = expectString(raw.pattern, `${where}.pattern`);
    let groups: number;
    try {
      groups = new RegExp(`${pattern}|`).exec("")?.length ?? 1;
    } catch (error) {
      throw new LineageError(
        `${where}.pattern is not a valid regular expression: ${(error as Error).message}`,
      );
    }
    if (groups < 2) throw new LineageError(`${where}.pattern needs a group, (…), around the value`);
    if (raw.major !== undefined && typeof raw.major !== "boolean") {
      throw new LineageError(`${where}.major must be true or false`);
    }
    return {
      name: expectString(raw.name, `${where}.name`),
      files: expectString(raw.files, `${where}.files`),
      pattern,
      major: raw.major === true,
    };
  });
  return { watch, features };
}

/** The layout part of a config, or an error saying the repository isn't set up as a source. */
export function sourceLayout(config: ConfigFile, label: string): Layout {
  const { units, map, configured } = config;
  if (units === undefined || map === undefined) {
    throw new LineageError(
      `${label}'s ${CONFIG_FILE} has no "units" and "map", so it isn't set up as a source.`,
    );
  }
  return createLayout({ units, map, configured: configured ?? [] });
}

/** A map prefix is a folder inside the unit ("server/") or the unit itself (""). */
function folder(value: string, where: string): string {
  if (value.startsWith("/") || value.split("/").includes("..")) {
    throw new LineageError(`${where} must be a relative folder without "..", not "${value}"`);
  }
  return value === "" || value.endsWith("/") ? value : `${value}/`;
}

export function createLayout(config: LayoutConfig): Layout {
  const segments = config.units.split("/");
  // parseConfig guarantees at least one "*"; unit ids start at the first
  const fixed = segments.slice(0, segments.indexOf("*"));
  const unitPattern = globToRegExp(config.units);
  const configured = config.configured.map(globToRegExp);
  // longest prefix wins, so "shared/ui/" can override "shared/"
  const rules = [...config.map].sort((a, b) => b.from.length - a.from.length);

  const inside = (unit: Unit, sourcePath: string) =>
    sourcePath.startsWith(`${unit.root}/`) ? sourcePath.slice(unit.root.length + 1) : null;

  return {
    units(sourcePaths) {
      const found = new Map<string, Unit>();
      for (const path of sourcePaths) {
        const parts = path.split("/");
        if (parts.length <= segments.length) continue;
        const root = parts.slice(0, segments.length).join("/");
        if (!found.has(root) && unitPattern.test(root)) {
          found.set(root, { id: parts.slice(fixed.length, segments.length).join("/"), root });
        }
      }
      return [...found.values()].sort((a, b) => a.id.localeCompare(b.id));
    },

    destination(unit, sourcePath) {
      const relative = inside(unit, sourcePath);
      if (relative === null) return null;
      const rule = rules.find((r) => relative.startsWith(r.from));
      return rule ? rule.to + relative.slice(rule.from.length) : null;
    },

    isConfigured(unit, sourcePath) {
      const relative = inside(unit, sourcePath);
      return relative !== null && matchesAny(relative, configured);
    },
  };
}

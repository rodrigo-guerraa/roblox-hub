import { LineageError } from "./errors.ts";
import { globToRegExp, matchesAny } from "./glob.ts";
import { expectArray, expectObject, expectString, onlyKeys } from "./validate.ts";

/** The file a source repository keeps at its root to tell lineage how its code lands in a copy. */
export const CONFIG_FILE = "lineage.config.json";

export interface ConfigFile {
  lineage: 1;
  /** Where copyable units live, e.g. `systems/*\/*`: each matching folder is one unit. */
  units: string;
  /** Where a unit's files land in a copy, by folder prefix inside the unit. Unmapped files are not copied. */
  map: { from: string; to: string }[];
  /** Files inside a unit that copies are expected to edit, such as settings. */
  configured: string[];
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
  onlyKeys(root, ["lineage", "units", "map", "configured"], at("top level"));
  if (root.lineage !== 1) throw new LineageError(`${at("lineage")} must be 1`);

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
  return { lineage: 1, units, map, configured };
}

/** A map prefix is a folder inside the unit ("server/") or the unit itself (""). */
function folder(value: string, where: string): string {
  if (value.startsWith("/") || value.split("/").includes("..")) {
    throw new LineageError(`${where} must be a relative folder without "..", not "${value}"`);
  }
  return value === "" || value.endsWith("/") ? value : `${value}/`;
}

export function createLayout(config: ConfigFile): Layout {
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

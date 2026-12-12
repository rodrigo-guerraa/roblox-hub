import { adopt, type Adoption } from "../adopt.ts";
import { LineageError } from "../errors.ts";
import { MANIFEST_FILE } from "../manifest.ts";
import type { Repository } from "../repository.ts";
import { loadLayout } from "./status.ts";

/** Rebuilds a record for a copy made before lineage, from the source's history. */
export async function adoptCopy(copy: Repository, source: Repository): Promise<Adoption> {
  const name = await source.githubName();
  if (name === null) {
    throw new LineageError(
      `${source.label} has no GitHub remote named origin, and lineage.json records the source as owner/name.`,
    );
  }
  const layout = await loadLayout(source, await source.head());
  return adopt(source, name, copy, layout);
}

export function formatAdoption(adoption: Adoption, copyLabel: string): string {
  const units = Object.entries(adoption.manifest.units);
  const unmatched =
    adoption.unmatched.length === 0
      ? []
      : [
          "",
          `Not recorded: ${adoption.unmatched.join(", ")}. The copy has files where these units would go, but none ever matched ${adoption.manifest.source}, so they weren't copied from it.`,
        ];
  if (units.length === 0) {
    return [
      `${copyLabel} has no files copied from ${adoption.manifest.source}.`,
      ...unmatched,
    ].join("\n");
  }
  const width = Math.max(...units.map(([id]) => id.length));
  const lines = units.map(([id, unit]) => {
    const files = Object.keys(unit.files).length;
    const exact = adoption.exact[id] ?? 0;
    const at = unit.version
      ? `${unit.version} ${unit.commit.slice(0, 7)}`
      : unit.commit.slice(0, 7);
    const estimated = files - exact;
    return `  ${id.padEnd(width)}  copied at ${at.padEnd(13)}  ${String(files)} file${files === 1 ? "" : "s"}, ${
      estimated === 0 ? "all exact" : `${String(estimated)} estimated`
    }`;
  });
  return [
    `${copyLabel} took ${String(units.length)} unit${units.length === 1 ? "" : "s"} from ${adoption.manifest.source} (as of commit ${adoption.copyCommit.slice(0, 7)}):`,
    ...lines,
    ...unmatched,
    "",
    `"Estimated" files match no commit of the source: the copy edited them, so where they were copied from is a best guess.`,
    `Save the record with --write (to ${MANIFEST_FILE} in a local copy) or --out <file>, then commit it.`,
  ].join("\n");
}

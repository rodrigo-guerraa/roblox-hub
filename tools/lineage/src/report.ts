import { STATE_ORDER, type FileState, type UnitComparison } from "./compare.ts";

const HINT: Record<FileState, string> = {
  diverged: "both changed it: merge by hand",
  behind: "the source changed it: copy it again",
  added: "new in the source since the copy",
  retired: "the source deleted or moved it",
  edited: "changed in the copy: worth porting back?",
  removed: "deleted in the copy",
  configured: "settings changed in the copy, as intended",
  current: "",
};

const short = (sha: string) => sha.slice(0, 7);

/** A table per unit, most pressing files first; `current` files only with `all`. */
export function formatStatus(units: readonly UnitComparison[], all = false): string {
  const blocks = units.map((unit) => {
    const at = unit.version ? `${unit.version}, ${short(unit.commit)}` : short(unit.commit);
    const lines = [`${unit.id}  (copied at ${at})  ${unit.state}`];
    const files = unit.files
      .filter((file) => all || file.state !== "current")
      .sort((a, b) => STATE_ORDER.indexOf(a.state) - STATE_ORDER.indexOf(b.state));
    for (const file of files) {
      const note = [HINT[file.state], file.estimated ? "copy point estimated" : ""]
        .filter(Boolean)
        .join("; ");
      lines.push(`  ${file.state.padEnd(10)}  ${file.path}${note ? `  (${note})` : ""}`);
    }
    return lines.join("\n");
  });
  return [...blocks, summarize(units)].join("\n\n");
}

/** One line counting units by state, e.g. "20 units: 2 behind, 1 edited, 17 current". */
export function summarize(units: readonly UnitComparison[]): string {
  const counts = STATE_ORDER.map(
    (state) => [state, units.filter((unit) => unit.state === state).length] as const,
  )
    .filter(([, count]) => count > 0)
    .map(([state, count]) => `${String(count)} ${state}`);
  const total = `${String(units.length)} unit${units.length === 1 ? "" : "s"}`;
  return counts.length > 0 ? `${total}: ${counts.join(", ")}` : total;
}

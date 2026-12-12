import { existsSync } from "node:fs";
import { writeFile } from "node:fs/promises";
import { join } from "node:path";
import { Command, CommanderError } from "commander";
import { readGhToken, resolveToken, type ReadGhToken } from "./auth.ts";
import { adoptCopy, formatAdoption } from "./commands/adopt.ts";
import { loadManifest, status } from "./commands/status.ts";
import { formatWhoAmI, whoami } from "./commands/whoami.ts";
import { LineageError } from "./errors.ts";
import { createGitHub, type GitHub } from "./github.ts";
import { formatManifest, MANIFEST_FILE } from "./manifest.ts";
import { planRelease, type ReleasePlan } from "./release.ts";
import { formatStatus } from "./report.ts";
import { LocalRepository, openRepository } from "./repository.ts";
import pkg from "../package.json" with { type: "json" };

/** Everything the commands touch outside themselves, so tests can supply their own. */
export interface Environment {
  env: NodeJS.ProcessEnv;
  readGhToken: ReadGhToken;
  fetch?: typeof fetch;
  out: (text: string) => void;
  err: (text: string) => void;
  /** Asks a yes-or-no question; null when no one can answer (no terminal). */
  confirm: (question: string) => Promise<boolean | null>;
}

async function confirmInTerminal(question: string): Promise<boolean | null> {
  if (!process.stdin.isTTY) return null;
  const { createInterface } = await import("node:readline/promises");
  const terminal = createInterface({ input: process.stdin, output: process.stderr });
  try {
    return /^y(es)?$/i.test((await terminal.question(`${question} [y/N] `)).trim());
  } finally {
    terminal.close();
  }
}

export const defaultEnvironment: Environment = {
  env: process.env,
  readGhToken,
  out: (text) => process.stdout.write(`${text}\n`),
  err: (text) => process.stderr.write(`${text}\n`),
  confirm: confirmInTerminal,
};

function formatPlan(plan: ReleasePlan, label: string): string {
  const since = plan.previous
    ? `${String(plan.commits.length)} commit${plan.commits.length === 1 ? "" : "s"} since ${plan.previous.tag}`
    : "no earlier release";
  return [
    `${label}: ${plan.tag} at ${plan.commit.slice(0, 7)} (${plan.reason}; ${since})`,
    "",
    plan.notes,
  ].join("\n");
}

function createProgram(environment: Environment): Command {
  const connect = async () => {
    const token = await resolveToken(environment.env, environment.readGhToken);
    const github = createGitHub(token.value, {
      ...(environment.fetch ? { fetch: environment.fetch } : {}),
      warn: environment.err,
      debug: Boolean(environment.env.LINEAGE_DEBUG),
    });
    return { token, github };
  };
  let client: Promise<GitHub> | undefined;
  const github = () => (client ??= connect().then(({ github }) => github));
  const open = (where: string) => openRepository(where, github);

  const program = new Command("lineage")
    .description("Track code copied from one repository into others.")
    .version(pkg.version)
    .exitOverride()
    .configureOutput({
      writeOut: (text) => {
        environment.out(text.trimEnd());
      },
      writeErr: (text) => {
        environment.err(text.trimEnd());
      },
    });

  program
    .command("whoami")
    .description("Show the GitHub account lineage acts as, and where its token came from.")
    .option("--json", "print the result as JSON")
    .action(async (options: { json?: boolean }) => {
      const { token, github } = await connect();
      const me = await whoami(github, token);
      environment.out(options.json ? JSON.stringify(me, null, 2) : formatWhoAmI(me));
    });

  program
    .command("status")
    .description("Report how far each file a copy took has moved from its source.")
    .argument("[copy]", "the copy: a local clone, or a GitHub repository as owner/name", ".")
    .option(
      "--source <where>",
      "read the source from here instead of the GitHub repository the record names",
    )
    .option(
      "--manifest <file>",
      `read the record from this file instead of the copy's committed ${MANIFEST_FILE}`,
    )
    .option("--all", "list files that are current too")
    .option("--json", "print the result as JSON")
    .action(
      async (
        where: string,
        options: { source?: string; manifest?: string; all?: boolean; json?: boolean },
      ) => {
        const copy = await open(where);
        const manifest = await loadManifest(copy, options.manifest);
        const source = await open(options.source ?? manifest.source);
        const units = await status(copy, source, manifest);
        environment.out(
          options.json ? JSON.stringify(units, null, 2) : formatStatus(units, options.all),
        );
      },
    );

  program
    .command("adopt")
    .description("Work out what a copy made before lineage took from its source, and record it.")
    .argument("[copy]", "the copy: a local clone, or a GitHub repository as owner/name", ".")
    .requiredOption(
      "--source <where>",
      "the source: a local clone, or a GitHub repository as owner/name",
    )
    .option("--write", `save the record as ${MANIFEST_FILE} in the copy (local clones only)`)
    .option("--out <file>", "save the record to this file")
    .option("--force", `replace an existing ${MANIFEST_FILE}`)
    .option("--json", "print the record instead of a summary")
    .action(
      async (
        where: string,
        options: { source: string; write?: boolean; out?: string; force?: boolean; json?: boolean },
      ) => {
        const copy = await open(where);
        if (options.write && !(copy instanceof LocalRepository)) {
          throw new LineageError(
            "--write needs a local clone of the copy; use --out <file> instead.",
          );
        }
        const target =
          options.write && copy instanceof LocalRepository
            ? join(copy.folder, MANIFEST_FILE)
            : options.out;
        if (target !== undefined && existsSync(target) && !options.force) {
          throw new LineageError(`${target} already exists; add --force to replace it.`);
        }

        const adoption = await adoptCopy(copy, await open(options.source));
        const text = formatManifest(adoption.manifest);
        environment.out(options.json ? text.trimEnd() : formatAdoption(adoption, copy.label));
        if (target !== undefined) {
          await writeFile(target, text, "utf8");
          environment.err(`Wrote ${target}.`);
        }
      },
    );

  program
    .command("release")
    .description(
      "After a publish, tag the commit with the next version and draft release notes for it.",
    )
    .argument("[repository]", "a local clone, or a GitHub repository as owner/name", ".")
    .option("--commit <sha>", "release this commit of the default branch instead of the newest")
    .option("--as <x.y.z>", "use this version instead of the proposed one")
    .option("--dry-run", "only show the plan and the notes")
    .option("--yes", "don't ask before creating the tag and the draft")
    .option("--json", "print the plan as JSON")
    .action(
      async (
        where: string,
        options: {
          commit?: string;
          as?: string;
          dryRun?: boolean;
          yes?: boolean;
          json?: boolean;
        },
      ) => {
        const repository = await open(where);
        const plan = await planRelease(repository, { commit: options.commit, version: options.as });
        environment.out(
          options.json ? JSON.stringify(plan, null, 2) : formatPlan(plan, repository.label),
        );
        if (options.dryRun) return;

        const record = { tag: plan.tag, commit: plan.commit, title: plan.tag, notes: plan.notes };
        if (!options.yes) {
          const question = `This will ${repository.describeRelease(record)}. Go ahead?`;
          const answer = await environment.confirm(question);
          if (answer === null) {
            throw new LineageError(
              "Nothing was created: there is no terminal to ask in. Add --yes to create it, or --dry-run to only look.",
            );
          }
          if (!answer) {
            environment.err("Nothing was created.");
            return;
          }
        }
        environment.err(await repository.recordRelease(record));
      },
    );

  return program;
}

/** Runs the command line and returns the exit code; errors meant for people are printed, not thrown. */
export async function run(
  args: string[],
  environment: Environment = defaultEnvironment,
): Promise<number> {
  try {
    await createProgram(environment).parseAsync(args, { from: "user" });
    return 0;
  } catch (error) {
    if (error instanceof CommanderError) return error.exitCode;
    if (error instanceof LineageError) {
      environment.err(`lineage: ${error.message}`);
      return 1;
    }
    throw error;
  }
}

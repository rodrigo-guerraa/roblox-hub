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
}

export const defaultEnvironment: Environment = {
  env: process.env,
  readGhToken,
  out: (text) => process.stdout.write(`${text}\n`),
  err: (text) => process.stderr.write(`${text}\n`),
};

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

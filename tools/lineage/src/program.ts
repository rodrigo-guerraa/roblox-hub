import { Command, CommanderError } from "commander";
import { readGhToken, resolveToken, type ReadGhToken } from "./auth.ts";
import { formatWhoAmI, whoami } from "./commands/whoami.ts";
import { LineageError } from "./errors.ts";
import { createGitHub } from "./github.ts";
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

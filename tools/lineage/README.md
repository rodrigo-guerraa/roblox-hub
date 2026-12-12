# lineage

Track code copied from one repository into others, and report how far each copy has drifted.

The hub's systems are copied into games, not installed as packages, so nothing records where a copy came from. lineage will record it, then report file by file whether the hub has moved on, the game has edited its copy, or both. The full design is in [`docs/design/lineage.md`](../../docs/design/lineage.md).

**Status:** steps 1 and 2 of the build order. It signs in to GitHub and has one command, `whoami`. The comparison engine is built and tested but not yet wired to a command: reading real repositories comes next.

## Run it

Needs Node 24 or later. From this folder:

```sh
npm ci
node src/cli.ts whoami
```

Node runs the TypeScript directly, so there is no build step.

```text
Signed in to GitHub as octo-dev (Octo Dev)
Token:      GitHub CLI login
Scopes:     repo, workflow
Rate limit: 4990 of 5000 requests left, resets 2027-01-15T08:00:00.000Z
```

Add `--json` for output a script can read.

### Signing in

lineage looks for a token the same way the GitHub CLI does: `GH_TOKEN`, then `GITHUB_TOKEN`, then the account signed in with `gh auth login`. The token is only sent to GitHub; it is never printed or saved. Set `LINEAGE_DEBUG=1` to see each failed request.

## Develop

```sh
npm run check   # type check, lint, format check and tests, as CI runs them
npm test        # tests only
npm run format  # apply Prettier
```

The tests answer GitHub's API with a small fake (`test/fake-github.ts`) that records every request, so they run offline and without a token.

| Path                             | What it holds                                                                                       |
| -------------------------------- | --------------------------------------------------------------------------------------------------- |
| `src/cli.ts`                     | Entry point                                                                                         |
| `src/program.ts`                 | The commands and their wiring; everything outside the process is passed in, so tests can replace it |
| `src/auth.ts`                    | Finding the token                                                                                   |
| `src/github.ts`                  | The GitHub client: Octokit with retries and rate-limit handling                                     |
| `src/commands/`                  | One file per command                                                                                |
| `src/config.ts`                  | `lineage.config.json`: what a unit is and where its files land in a copy                            |
| `src/manifest.ts`                | `lineage.json`: the record of what a copy took, read and written                                    |
| `src/compare.ts`                 | The three-way comparison and the file states                                                        |
| `src/hash.ts`                    | Git's blob hash                                                                                     |
| `src/glob.ts`, `src/validate.ts` | Small helpers for globs and hand-written JSON                                                       |
